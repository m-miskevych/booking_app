require "rails_helper"

RSpec.describe "Booking journey", type: :system do
  { "desktop" => {}, "mobile" => { mobile: true } }.each do |size, metadata|
    describe "at #{size} size", **metadata do
      it "lets the trainer book a client and the client book a time (SPEC 5.1, 9.1, 4.1, 4.2, 10.1)" do
        trainer = create(:trainer)
        anna = create(:completed_client, trainer: trainer, name: "Anna Nováková")
        boris = create(:completed_client, trainer: trainer, name: "Boris Kováč")
        target = Time.zone.today + 10
        target += 2 if target.sunday? || target.saturday?
        date = target.iso8601
        range_for(trainer, date, "08:00", "14:00")

        sign_in trainer
        visit trainer_calendar_path(date: date, view: "day")
        find("summary", text: "Pridať").click
        click_link "Rezervácia"
        expect(page).to have_current_path(new_trainer_booking_path(date: date))

        select "Anna Nováková", from: "Klient"
        select "10:30", from: "Začiatok"
        expect(page).to have_content("Koniec: 11:30")
        click_button "Vytvoriť rezerváciu"
        expect(page).to have_content("Rezervácia bola potvrdená.")
        expect(page).to have_content("Anna Nováková")
        expect(page).to have_content("10:30–11:30")
        expect(page).to have_content("Potvrdená")

        click_link "Späť"
        expect(page).to have_current_path(trainer_calendar_path(date: date))
        expect(page).to have_css("[data-kind='booking']", text: "Anna Nováková")
        find("[data-kind='booking']").click
        expect(page).to have_content("Detail rezervácie")

        Capybara.using_session("client") do
          log_in_through_form(boris)
          visit client_calendar_path(date: date)
          expect(page).to have_no_content("10:30–11:30")
          expect(page).to have_no_content("10:00–11:00")
          click_link "12:00–13:00"
          expect(page).to have_content("Zhrnutie rezervácie")
          expect(page).to have_content("12:00–13:00")
          expect(page).to have_no_content("Neskoré zrušenie")
          click_button "Potvrdiť rezerváciu"
          expect(page).to have_content("Rezervácia bola potvrdená.")
          expect(page).to have_content("Potvrdená")

          click_link "Môj profil"
          expect(page).to have_current_path(client_profile_path)
          expect(page).to have_content("12:00–13:00")
          click_link "Minulé"
          expect(page).to have_content("Nemáte žiadne minulé rezervácie.")
        end

        visit trainer_client_path(boris)
        expect(page).to have_content("12:00–13:00")
        click_link "Minulé"
        expect(page).to have_content("Klient nemá žiadne minulé rezervácie.")
      end
    end
  end
end
