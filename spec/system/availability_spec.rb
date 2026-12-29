require "rails_helper"

RSpec.describe "Availability journey", type: :system do
  { "desktop" => {}, "mobile" => { mobile: true } }.each do |size, metadata|
    describe "at #{size} size", **metadata do
      it "lets the trainer add, split and remove availability and the client see the times (SPEC 3.1, 3.3, 4.1, 8.1)" do
        trainer = create(:trainer)
        client = create(:completed_client, trainer: trainer)
        target = Time.zone.today + 10
        target += 2 if target.sunday? || target.saturday? # DST changes happen on Sundays
        date = target.iso8601
        sign_in trainer

        visit trainer_calendar_path(date: date, view: "day")
        find("summary", text: "Pridať").click
        click_link "Dostupnosť"
        expect(page).to have_current_path(new_trainer_availability_range_path(date: date))

        select "08:00", from: "Začiatok"
        select "19:00", from: "Koniec"
        click_button "Uložiť dostupnosť"
        expect(page).to have_current_path(trainer_calendar_path(date: date))
        expect(page).to have_content("Dostupnosť bola uložená.")
        expect(page).to have_content("08:00–19:00")

        click_link "08:00–19:00"
        expect(page).to have_content("Upraviť dostupnosť")
        select "12:00", from: "removal_start_time"
        select "13:00", from: "removal_end_time"
        click_button "Odstrániť časť"
        expect(page).to have_content("Dostupnosť bola odstránená.")
        expect(page).to have_content("08:00–12:00")
        expect(page).to have_content("13:00–19:00")

        Capybara.using_session("client") do
          log_in_through_form(client)
          visit client_calendar_path(date: date)
          expect(page).to have_content("08:00–09:00")
          expect(page).to have_content("11:00–12:00")
          expect(page).to have_content("13:00–14:00")
          expect(page).to have_no_content("11:30–12:30")
          visit client_calendar_path(date: (target + 1).iso8601)
          expect(page).to have_content("Na tento deň nie sú dostupné žiadne termíny")
        end
      end
    end
  end
end
