require "rails_helper"

# SPEC 4.1, 4.2, 8.1, 10.1, 10.2, 20.1, 20.2 and the mobile constraint; DESIGN.md 6.5, 6.6.
RSpec.describe "Calendars and navigation", type: :system do
  { "desktop" => { week: true }, "mobile" => { mobile: true, week: false } }.each do |size, options|
    metadata = options.except(:week)
    week_default = options[:week]

    describe "at #{size} size", **metadata do
      let(:trainer) { create(:trainer) }
      let(:anna) { create(:completed_client, trainer: trainer, name: "Anna Nováková") }
      let(:target) do
        day = Time.zone.today + 10
        day += 2 if day.saturday? || day.sunday?
        day
      end

      it "opens the day view on a narrow screen and the week view on a wide one, and keeps a chosen view (§6.6)" do
        sign_in trainer
        visit trainer_calendar_path
        if week_default
          expect(page).to have_css("[data-calendar='week']")
          expect(page).to have_css("[data-date]", count: 7)
        else
          # The controller ran (it recorded its decision) and left the day view in place.
          expect(page).to have_css("[data-calendar='day'][data-calendar-view-state='stayed']")
          expect(page).to have_css("[data-date]", count: 1)
          expect(page).to have_no_css("[data-calendar='week']", wait: 1)
        end

        visit trainer_calendar_path(view: "day")
        expect(page).to have_css("[data-calendar='day'][data-view-chosen='true'][data-calendar-view-state='kept']")
        expect(page).to have_css("[data-date]", count: 1)
        visit trainer_calendar_path(view: "week")
        expect(page).to have_css("[data-calendar='week'][data-view-chosen='true']")
        expect(page).to have_css("[data-date]", count: 7)
      end

      if week_default
        it "switches to the week view without adding a browser history entry (§6.6)" do
          sign_in trainer
          visit new_trainer_client_path
          expect(page).to have_current_path(new_trainer_client_path)
          length_before = page.evaluate_script("window.history.length")

          visit trainer_calendar_path
          expect(page).to have_css("[data-calendar='week']")
          expect(page).to have_css("[data-date]", count: 7)
          expect(page.evaluate_script("window.history.length")).to eq(length_before + 1)

          page.go_back
          expect(page).to have_current_path(new_trainer_client_path)
        end
      end

      it "navigates dates, jumps to today, switches views and returns from a booking to the same date and view (SPEC 4.1, 4.2)" do
        range_for(trainer, target.iso8601, "08:00", "14:00")
        booking_for(trainer, target.iso8601, "10:00", client: anna, created_by: trainer)
        sign_in trainer

        visit trainer_calendar_path(date: target.iso8601, view: "day")
        expect(page).to have_css("[data-kind='availability']", text: "08:00–14:00")
        expect(page).to have_css("[data-kind='booking']", text: "Anna Nováková")
        expect(page).to have_content("10:00–11:00")

        click_link "Nasledujúci"
        expect(page).to have_current_path(trainer_calendar_path(date: (target + 1).iso8601, view: "day"))
        expect(page).to have_no_css("[data-kind='booking']")
        click_link "Predchádzajúci"
        expect(page).to have_current_path(trainer_calendar_path(date: target.iso8601, view: "day"))
        click_link "Predchádzajúci"
        expect(page).to have_current_path(trainer_calendar_path(date: (target - 1).iso8601, view: "day"))
        click_link "Dnes"
        expect(page).to have_current_path(trainer_calendar_path(date: Time.zone.today.iso8601, view: "day"))

        visit trainer_calendar_path(date: target.iso8601, view: "day")
        click_link "Týždeň"
        expect(page).to have_current_path(trainer_calendar_path(date: target.iso8601, view: "week"))
        expect(page).to have_css("[data-date]", count: 7)
        expect(page).to have_css("[data-kind='booking']", text: "Anna Nováková")
        find("[data-kind='booking']").click
        expect(page).to have_content("Detail rezervácie")
        expect(page).to have_content("Potvrdená")
        click_link "Späť"
        expect(page).to have_current_path(trainer_calendar_path(date: target.iso8601, view: "week"))
      end

      it "offers one Pridať button with the choices Dostupnosť and Rezervácia (§6.5)" do
        sign_in trainer
        visit trainer_calendar_path(date: target.iso8601, view: "day")
        expect(page).to have_css("summary", text: "Pridať", count: 1)
        expect(page).to have_no_link("Rezervácia")
        find("summary", text: "Pridať").click
        expect(page).to have_link("Dostupnosť", href: new_trainer_availability_range_path(date: target.iso8601))
        expect(page).to have_link("Rezervácia", href: new_trainer_booking_path(date: target.iso8601))
      end

      it "shows the client the empty state, available times, own sessions and the profile tabs (SPEC 8.1, 10.1, 10.2, 20.2)" do
        sign_in anna
        visit client_calendar_path(date: target.iso8601)
        expect(page).to have_content("Na tento deň nie sú dostupné žiadne termíny")

        range_for(trainer, target.iso8601, "12:00", "15:00")
        booking_for(trainer, target.iso8601, "13:00", client: anna, created_by: anna)
        visit client_calendar_path(date: target.iso8601)
        expect(page).to have_link("12:00–13:00", href: /client\/bookings\/new/)
        expect(page).to have_no_link("13:00–14:00", href: /client\/bookings\/new/)
        click_link "13:00–14:00", href: /client\/bookings\/\d+/
        expect(page).to have_content("Detail rezervácie")
        click_link "Späť"
        expect(page).to have_current_path(client_calendar_path(date: target.iso8601))

        click_link "Môj profil"
        expect(page).to have_content("Anna Nováková")
        expect(page).to have_content("13:00–14:00")
        click_link "Zrušené"
        expect(page).to have_content("Nemáte žiadne zrušené rezervácie.")
        click_link "Naplánované"
        find("a", text: "13:00–14:00").click
        expect(page).to have_content("Detail rezervácie")
        click_link "Späť"
        expect(page).to have_current_path(client_profile_path(tab: "planned"))
      end

      it "shows the trainer the cancellations overview and the empty state, and returns to it (SPEC 20.1)" do
        sign_in trainer
        visit trainer_calendar_path
        click_link "Zrušené"
        expect(page).to have_current_path(trainer_cancellations_path)
        expect(page).to have_content("Žiadne zrušené rezervácie.")

        cancelled = create(:cancelled_booking, trainer: trainer, client: anna, starts_at: local(target.iso8601, "10:00"))
        visit trainer_cancellations_path
        expect(page).to have_content("Anna Nováková")
        find("[data-kind='booking'] a").click
        expect(page).to have_content("Detail rezervácie")
        expect(page).to have_current_path(trainer_booking_path(cancelled, return_to: trainer_cancellations_path))
        click_link "Späť"
        expect(page).to have_current_path(trainer_cancellations_path)
      end
    end
  end
end
