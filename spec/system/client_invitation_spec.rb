require "rails_helper"

RSpec.describe "Client management journey", type: :system do
  { "desktop" => {}, "mobile" => { mobile: true } }.each do |size, metadata|
    describe "at #{size} size", **metadata do
      it "creates a client, sends the invitation and lets the client accept it (SPEC 2.1, 2.2, 7.1)" do
        trainer = create(:trainer, name: "Jana Trénerová", email: "trener@example.com")
        ActionMailer::Base.deliveries.clear
        sign_in trainer

        visit trainer_clients_path
        expect(page).to have_content("Zatiaľ nemáte žiadnych klientov.")
        click_link "Pridať klienta", match: :first
        expect(page).to have_current_path(new_trainer_client_path)

        fill_in "Meno", with: "Eva Nováková"
        fill_in "E-mail", with: "eva@example.com"
        click_button "Pridať klienta"

        expect(page).to have_content("Klient bol pridaný.")
        expect(page).to have_content("Pozvánka neodoslaná")
        click_button "Poslať pozvánku"

        expect(page).to have_content("Pozvánka odoslaná, platná do")
        expect(ActionMailer::Base.deliveries.size).to eq(1)
        link = ActionMailer::Base.deliveries.last.html_part.decoded[/href="([^"]*invitation_token[^"]*)"/, 1]

        Capybara.using_session("client") do
          visit link.sub(%r{\Ahttp://example.com}, "")
          expect(page).to have_content("Eva Nováková")
          expect(page).to have_content("eva@example.com")

          fill_in "user_password", with: "abc"
          fill_in "user_password_confirmation", with: "abc"
          click_button "Vytvoriť účet"
          expect(page).to have_content("Heslo musí mať aspoň 12 znakov.")

          fill_in "user_password", with: "Silne-heslo-2026"
          fill_in "user_password_confirmation", with: "Silne-heslo-2026"
          click_button "Vytvoriť účet"

          expect(page).to have_current_path(client_calendar_path)
          expect(page).to have_content("Účet bol vytvorený.")
        end

        visit trainer_clients_path
        expect(page).to have_content("Účet vytvorený")
      end
    end
  end
end
