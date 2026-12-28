require "rails_helper"

RSpec.describe "Authentication journeys", type: :system do
  { "desktop" => {}, "mobile" => { mobile: true } }.each do |size, metadata|
    describe "at #{size} size", **metadata do
      it "registers a trainer, logs out and logs in again (SPEC 1.1-1.3)" do
        visit root_path
        expect(page).to have_current_path(new_user_session_path)
        click_link "Registrovať sa ako tréner"
        expect(page).to have_current_path(new_trainer_path)

        fill_in "Meno", with: "Jana Trénerová"
        fill_in "E-mail", with: "jana@example.com"
        fill_in "user_password", with: "Heslo-12345678"
        fill_in "user_password_confirmation", with: "Heslo-12345678"
        click_button "Vytvoriť účet"

        expect(page).to have_current_path(trainer_calendar_path, ignore_query: true)
        expect(page).to have_css("h1", text: "Kalendár trénera")

        find("summary", text: "Jana Trénerová").click
        click_button "Odhlásiť sa"
        expect(page).to have_current_path(new_user_session_path)

        visit trainer_calendar_path
        expect(page).to have_current_path(new_user_session_path)

        fill_in "E-mail", with: "jana@example.com"
        fill_in "Heslo", with: "Heslo-12345678"
        click_button "Prihlásiť sa"
        expect(page).to have_current_path(trainer_calendar_path, ignore_query: true)
      end

      it "shows an error for wrong credentials and lets a client log in (SPEC 1.2, 7.2)" do
        create(:completed_client, email: "klient@example.com")
        visit new_user_session_path

        fill_in "E-mail", with: "klient@example.com"
        fill_in "Heslo", with: "Zle-heslo-123"
        click_button "Prihlásiť sa"
        expect(page).to have_content("Nesprávny e-mail alebo heslo.")

        fill_in "E-mail", with: "klient@example.com"
        fill_in "Heslo", with: "Heslo-12345678"
        click_button "Prihlásiť sa"
        expect(page).to have_current_path(client_calendar_path)
      end

      it "recovers a password through the emailed link (SPEC 19.1, 19.2)" do
        trainer = create(:trainer, email: "trener@example.com")
        ActionMailer::Base.deliveries.clear
        visit new_user_session_path
        click_link "Zabudnuté heslo"
        expect(page).to have_current_path(new_user_password_path)
        fill_in "E-mail", with: trainer.email
        click_button "Poslať odkaz"
        expect(page).to have_content("poslali sme na ňu odkaz na obnovenie hesla")

        link = ActionMailer::Base.deliveries.last.html_part.decoded[/href="([^"]*reset_password_token[^"]*)"/, 1]
        visit link.sub(%r{\Ahttp://example.com}, "")
        fill_in "user_password", with: "Nove-heslo-2026"
        fill_in "user_password_confirmation", with: "Nove-heslo-2026"
        click_button "Nastaviť nové heslo"

        expect(page).to have_current_path(new_user_session_path)
        expect(page).to have_content("Heslo bolo zmenené.")
      end

      it "toggles password visibility and marks the password hints while typing" do
        visit new_trainer_path

        expect(page).to have_css("[data-controller~='password-hints']")
        expect(find("#user_password")[:type]).to eq("password")
        click_button "Zobraziť heslo", match: :first
        expect(find("#user_password")[:type]).to eq("text")
        click_button "Skryť heslo"
        expect(find("#user_password")[:type]).to eq("password")

        expect(page).to have_css("[data-rule][data-met='false']", count: 4)
        find("#user_password").fill_in with: "Abcdefghij-1"
        expect(page).to have_css("[data-rule][data-met='true']", count: 4)
        find("#user_password").fill_in with: "abc"
        expect(page).to have_css("[data-rule][data-met='false']", count: 4)
        find("#user_password").fill_in with: "ABCDEFGHIJK"
        expect(page).to have_css("[data-rule='uppercase'][data-met='true']")
        expect(page).to have_css("[data-rule='length'][data-met='false']")
      end

      it "renders Tailwind styles on the login page" do
        visit new_user_session_path

        expect(page).to have_css("h1", text: "Rezervácie tréningov")
        expect(page.evaluate_script("getComputedStyle(document.querySelector('h1')).fontWeight")).to eq("700")
        expect(page.evaluate_script("getComputedStyle(document.querySelector('h1')).color")).not_to eq("rgb(0, 0, 0)")
      end
    end
  end
end
