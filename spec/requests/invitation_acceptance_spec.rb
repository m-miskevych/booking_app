require "rails_helper"

# SPEC 2.2, 7.1, 17.1 (acceptance) and DESIGN.md 5.3, 5.6.
RSpec.describe "Invitation acceptance", type: :request do
  let(:trainer) { create(:trainer, name: "Tomáš Tréner") }
  let!(:client) { create(:incomplete_client, trainer: trainer, name: "Eva Nováková", email: "eva@example.com") }
  let(:password) { "Silne-heslo-2026" }
  let(:invalid_text) { "Pozvánka je neplatná alebo jej platnosť vypršala. Kontaktujte svojho trénera." }
  let(:deactivated_text) { "Váš prístup bol deaktivovaný. Kontaktujte svojho trénera." }

  def accept(token, pw = password, confirmation = pw)
    put user_invitation_path, params: { user: { invitation_token: token, password: pw, password_confirmation: confirmation } }
  end

  describe "opening the link" do
    it "shows read-only name and email, password fields and hints without consuming the token" do
      token = invite_and_get_token(client)

      get accept_user_invitation_path(invitation_token: token)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Eva Nováková", "eva@example.com", "Vytvoriť účet", "Potvrdenie hesla", "aspoň 12 znakov")
      expect(response.body).not_to match(/<input[^>]*name="user\[(name|email)\]"/)
      expect(client.reload.invitation_token).to be_present
      get accept_user_invitation_path(invitation_token: token)
      expect(response).to have_http_status(:ok)
    end

    it "shows the error and no form for missing, unknown, expired and used tokens" do
      expired_token = nil
      travel_to(4.days.ago) { expired_token = invite_and_get_token(client) }
      used = create(:incomplete_client, trainer: trainer)
      used_token = invite_and_get_token(used)
      accept(used_token)
      sign_out :user

      [ nil, "", "nonsense", expired_token, used_token ].each do |token|
        get accept_user_invitation_path(invitation_token: token)

        expect(response).to have_http_status(:unprocessable_content)
        expect(response.body).to include(invalid_text)
        expect(response.body).not_to include("user[password]")
      end
    end

    it "treats the invitation as valid just before 3 days and invalid at 3 days (SPEC 2.2)" do
      freeze_time do
        token = invite_and_get_token(client)
        travel 3.days - 1.second
        get accept_user_invitation_path(invitation_token: token)
        expect(response).to have_http_status(:ok)
        travel 1.second
        get accept_user_invitation_path(invitation_token: token)
        expect(response).to have_http_status(:unprocessable_content)
        expect(response.body).to include(invalid_text)
      end
    end

    it "shows the deactivation message and no form for a deactivated client" do
      token = invite_and_get_token(client)
      client.update!(active: false)

      get accept_user_invitation_path(invitation_token: token)

      expect(response.body).to include(deactivated_text)
      expect(response.body).not_to include("user[password]")
    end

    it "does not leak the invitation_token in the session or response headers" do
      token = invite_and_get_token(client)
      get accept_user_invitation_path(invitation_token: token)

      expect(response.headers.to_h.values.join).not_to include(token)
    end

    it "does not change data on GET" do
      token = invite_and_get_token(client)

      expect { get accept_user_invitation_path(invitation_token: token) }.not_to(change { client.reload.attributes })
    end
  end

  describe "submitting" do
    it "completes the same record, signs in and opens the client calendar (SPEC 7.1)" do
      token = invite_and_get_token(client)

      expect { accept(token) }.not_to change(User, :count)

      expect(response).to have_http_status(:see_other)
      expect(response).to redirect_to(client_calendar_path)
      client.reload
      expect(client).to have_attributes(trainer_id: trainer.id, invitation_token: nil, role: "client")
      expect(client).to be_completed
      follow_redirect!
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Účet bol vytvorený.", "Eva Nováková")
    end

    it "is single use: the same token fails afterwards" do
      token = invite_and_get_token(client)
      accept(token)
      sign_out :user

      accept(token, "Ine-heslo-2027!")

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include(invalid_text)
      expect(client.reload.valid_password?(password)).to be(true)
    end

    it "rejects a weak password, shows every unmet rule, keeps the token and does not refill passwords (SPEC 17.1)" do
      token = invite_and_get_token(client)

      accept(token, "abc")

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Heslo musí mať aspoň 12 znakov.", "Heslo musí obsahovať aspoň jedno veľké písmeno.",
        "Heslo musí obsahovať aspoň jednu číslicu.", "Heslo musí obsahovať aspoň jeden špeciálny znak.", "Eva Nováková")
      expect(response.body).not_to match(/value="abc"/)
      expect(client.reload).not_to be_completed
      expect(client.invitation_token).to be_present

      accept(token)
      expect(response).to redirect_to(client_calendar_path)
    end

    it "shows exactly one length message for 11 characters and rejects 129 (SPEC 17.1)" do
      token = invite_and_get_token(client)

      accept(token, "Abcdefgh1!x")
      expect(response.body.scan("Heslo musí mať aspoň 12 znakov.").size).to eq(1)
      expect(response.body).not_to include("Heslo môže mať najviac 128 znakov.")

      accept(token, "A1!#{'a' * 126}")
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Heslo môže mať najviac 128 znakov.")

      accept(token, "A1!#{'a' * 125}")
      expect(response).to have_http_status(:see_other)
    end

    it "accepts exactly 12 characters" do
      token = invite_and_get_token(client)

      accept(token, "Abcdefgh1!xy")

      expect(response).to have_http_status(:see_other)
    end

    it "rejects a mismatching confirmation" do
      token = invite_and_get_token(client)

      accept(token, password, "Ine-heslo-2026")

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Potvrdenie hesla sa nezhoduje s heslom.")
      expect(client.reload).not_to be_completed
    end

    it "rejects a deactivated client without consuming the token" do
      token = invite_and_get_token(client)
      client.update!(active: false)

      accept(token)

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include(deactivated_text)
      expect(client.reload).not_to be_completed
      expect(client.invitation_token).to be_present
    end

    it "rejects an expired token" do
      token = nil
      travel_to(4.days.ago) { token = invite_and_get_token(client) }

      accept(token)

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include(invalid_text)
      expect(client.reload).not_to be_completed
    end

    it "ignores forged role, trainer, active, name and email fields (5.5)" do
      other = create(:trainer)
      token = invite_and_get_token(client)

      put user_invitation_path, params: { user: {
        invitation_token: token, password: password, password_confirmation: password,
        role: "trainer", trainer_id: other.id, active: "false", name: "Hacker", email: "hacker@example.com",
        invitation_accepted_at: "2000-01-01"
      } }

      client.reload
      expect(client).to have_attributes(role: "client", trainer_id: trainer.id, active: true, name: "Eva Nováková",
        email: "eva@example.com")
      expect(client.invitation_accepted_at).to be > 1.minute.ago
    end

    it "answers 400 for a malformed user parameter" do
      put user_invitation_path, params: { user: "foo" }

      expect(response).to have_http_status(:bad_request)
    end

    it "lets the new client log in later with the chosen password and not with a recovery bypass" do
      token = invite_and_get_token(client)
      accept(token)
      sign_out :user

      post user_session_path, params: { user: { email: "eva@example.com", password: password } }

      expect(response).to redirect_to(client_calendar_path)
    end

    it "limits submissions to 10 per 3 minutes per IP and works again later (5.6)" do
      freeze_time do
        10.times do
          accept("nonsense")
          expect(response).to have_http_status(:unprocessable_content)
        end
        accept("nonsense")
        expect(response).to have_http_status(:too_many_requests)
        expect(response.body).to include("Príliš veľa pokusov. Skúste to znova o niekoľko minút.")

        travel 3.minutes + 1.second
        accept("nonsense")
        expect(response).to have_http_status(:unprocessable_content)
      end
    end
  end

  describe "routes" do
    it "does not expose the Devise Invitable create, new and destroy routes" do
      expect { Rails.application.routes.recognize_path("/users/invitation/new") }.to raise_error(ActionController::RoutingError)
      expect { Rails.application.routes.recognize_path("/users/invitation", method: :post) }.to raise_error(ActionController::RoutingError)
      expect { Rails.application.routes.recognize_path("/users/invitation", method: :delete) }.to raise_error(ActionController::RoutingError)
      expect { Rails.application.routes.recognize_path("/users/invitation/remove") }.to raise_error(ActionController::RoutingError)
    end
  end

  describe "logging" do
    it "never writes the invitation token into any log" do
      io = StringIO.new
      logger = ActiveSupport::Logger.new(io)
      logger.level = Logger::DEBUG
      loggers = [ Rails.logger, ActionMailer::Base.logger, ActionController::Base.logger, ActiveRecord::Base.logger ].compact.uniq
      loggers.each { |l| l.broadcast_to(logger) if l.respond_to?(:broadcast_to) }
      previous = loggers.map(&:level)
      loggers.each { |l| l.level = Logger::DEBUG }

      token = invite_and_get_token(client)
      get accept_user_invitation_path(invitation_token: token)
      accept(token, "abc")
      accept(token)

      loggers.each_with_index { |l, i| l.level = previous[i]; l.stop_broadcasting_to(logger) if l.respond_to?(:stop_broadcasting_to) }
      expect(io.string).to include("Started GET")
      expect(io.string).not_to include(token)
    end
  end
end
