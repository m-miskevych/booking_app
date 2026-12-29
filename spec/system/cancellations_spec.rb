require "rails_helper"

RSpec.describe "Cancellation journey", type: :system do
  { "desktop" => {}, "mobile" => { mobile: true } }.each do |size, metadata|
    describe "at #{size} size", **metadata do
      it "lets a client cancel late with a warning, and the trainer see and clear the marker (SPEC 11.1, 15.1, 15.2, 20.1, 20.2)" do
        trainer = create(:trainer)
        anna = create(:completed_client, trainer: trainer, name: "Anna Nováková")
        starts = 5.hours.from_now.in_time_zone
        starts = starts.change(min: starts.min < 30 ? 0 : 30)
        booking = create(:booking, trainer: trainer, client: anna, starts_at: starts)

        sign_in anna
        visit client_booking_path(booking, return_to: client_profile_path)
        expect(page).to have_current_path(client_booking_path(booking, return_to: client_profile_path))
        expect(page).to have_content("Do začiatku tréningu zostáva menej ako 12 hodín")
        click_button "Potvrdiť zrušenie"
        expect(page).to have_content("Rezervácia bola zrušená.")
        expect(page).to have_content("Neskoré zrušenie")
        click_link "Späť"
        expect(page).to have_current_path(client_profile_path)
        click_link "Zrušené"
        expect(page).to have_content("Zrušil: klient")
        expect(page).to have_content("Neskoré zrušenie")

        Capybara.using_session("trainer") do
          log_in_through_form(trainer)
          visit trainer_calendar_path
          click_link "Zrušené"
          expect(page).to have_current_path(trainer_cancellations_path)
          expect(page).to have_content("Anna Nováková")
          expect(page).to have_content("Neskoré zrušenie")
          find("[data-kind='booking']").click
          expect(page).to have_content("Detail rezervácie")
          click_button "Odstrániť označenie"
          expect(page).to have_content("Označenie „Neskoré zrušenie“ bolo odstránené.")
          click_link "Späť"
          expect(page).to have_current_path(trainer_cancellations_path)
          expect(page).to have_content("Zrušil: klient")
          expect(page).to have_no_content("Neskoré zrušenie")
        end

        visit client_profile_path(tab: "cancelled")
        expect(page).to have_content("Zrušil: klient")
        expect(page).to have_no_content("Neskoré zrušenie")
      end

      it "lets the trainer cancel after a confirmation dialog and keeps the dialog dismissible (SPEC 6.1)" do
        trainer = create(:trainer)
        anna = create(:completed_client, trainer: trainer, name: "Anna Nováková")
        booking = create(:booking, trainer: trainer, client: anna, starts_at: 3.days.from_now.in_time_zone.change(min: 0))

        sign_in trainer
        visit trainer_booking_path(booking, return_to: trainer_calendar_path)
        expect(page).to have_content("Detail rezervácie")
        dismiss_confirm("Naozaj chcete zrušiť túto rezerváciu?") { click_button "Zrušiť rezerváciu" }
        expect(booking.reload.status).to eq("confirmed")

        accept_confirm { click_button "Zrušiť rezerváciu" }
        expect(page).to have_content("Rezervácia bola zrušená.")
        expect(page).to have_content("Zrušil")
        expect(booking.reload).to have_attributes(status: "cancelled", late_cancellation: false)
        expect(page).to have_no_button("Zrušiť rezerváciu")
      end
    end
  end
end
