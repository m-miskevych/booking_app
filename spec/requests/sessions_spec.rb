require "rails_helper"

RSpec.describe "Login and logout", type: :request do
  let(:password) { "Heslo-12345678" }
  let(:invalid_text) { "Nesprávny e-mail alebo heslo." }

  def log_in(email, pass = password)
    post user_session_path, params: { user: { email: email, password: pass } }
  end

  it "shows the login page with the recovery and registration links" do
    get new_user_session_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Prihlásiť sa", "Zabudnuté heslo", "Registrovať sa ako tréner")
  end

  describe "trainer (SPEC 1.2)" do
    let!(:trainer) { create(:trainer, email: "trener@example.com") }

    it "opens the trainer calendar with correct credentials" do
      log_in("trener@example.com")

      expect(response).to redirect_to(trainer_calendar_path)
      follow_redirect!
      expect(response).to have_http_status(:ok)
      expect(response.body).to include(trainer.name)
    end

    it "accepts the email in any letter case and with spaces" do
      log_in("  TRENER@example.com ")
      expect(response).to redirect_to(trainer_calendar_path)
    end

    it "keeps the user logged out with an error for a wrong password" do
      log_in("trener@example.com", "Zle-heslo-123")

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include(invalid_text)
      get trainer_calendar_path
      expect(response).to redirect_to(new_user_session_path)
    end

    it "shows the same error for an unknown email (no account enumeration)" do
      log_in("nikto@example.com")

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include(invalid_text)
    end
  end

  describe "client (SPEC 7.2)" do
    it "lets an active, completed client log in and opens the client calendar" do
      client = create(:completed_client, email: "klient@example.com")
      log_in("klient@example.com")

      expect(response).to redirect_to(client_calendar_path)
      follow_redirect!
      expect(response).to have_http_status(:ok)
      expect(response.body).to include(client.name)
    end

    it "rejects wrong credentials" do
      create(:completed_client, email: "klient@example.com")
      log_in("klient@example.com", "Zle-heslo-123")

      expect(response.body).to include(invalid_text)
      get client_calendar_path
      expect(response).to redirect_to(new_user_session_path)
    end

    it "rejects a client who has not created an account, with the generic error" do
      create(:client_with_valid_invitation, email: "novy@example.com")
      log_in("novy@example.com", password)

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include(invalid_text)
      get client_calendar_path
      expect(response).to redirect_to(new_user_session_path)
    end

    it "rejects a client without any password (incomplete record, empty password)" do
      create(:incomplete_client, email: "novy@example.com")
      log_in("novy@example.com", "")

      expect(response.body).to include(invalid_text)
    end

    it "rejects a deactivated client with correct credentials and shows the deactivation message" do
      create(:deactivated_client, email: "stary@example.com")
      log_in("stary@example.com")
      follow_redirect! if response.redirect?

      expect(response.body).to include("Váš prístup bol deaktivovaný. Kontaktujte svojho trénera.")
      get client_calendar_path
      expect(response).to redirect_to(new_user_session_path)
    end

    it "does not reveal the deactivation for a wrong password" do
      create(:deactivated_client, email: "stary@example.com")
      log_in("stary@example.com", "Zle-heslo-123")

      expect(response.body).to include(invalid_text)
      expect(response.body).not_to include("deaktivovaný")
    end

    it "ends an open session of a client deactivated meanwhile, on the next request (SPEC 6A.1)" do
      client = create(:completed_client, email: "klient@example.com")
      log_in("klient@example.com")
      get client_calendar_path
      expect(response).to have_http_status(:ok)

      client.update!(active: false)

      get client_calendar_path
      expect(response).to redirect_to(new_user_session_path)
      follow_redirect!
      expect(response.body).to include("Váš prístup bol deaktivovaný. Kontaktujte svojho trénera.")
      get client_calendar_path
      expect(response).to redirect_to(new_user_session_path)
    end

    it "ends an open session of a client whose record is no longer completed" do
      client = create(:completed_client)
      sign_in client
      client.update_columns(invitation_accepted_at: nil)

      get client_calendar_path
      expect(response).to redirect_to(new_user_session_path)
    end
  end

  describe "logout (SPEC 1.3, 7.3)" do
    it "shows the login page and requires login for protected pages and direct links again" do
      trainer = create(:trainer)
      sign_in trainer
      get trainer_calendar_path
      expect(response).to have_http_status(:ok)

      delete destroy_user_session_path
      expect(response).to redirect_to(new_user_session_path)
      follow_redirect!
      expect(response.body).to include("Prihlásiť sa")

      get trainer_calendar_path
      expect(response).to redirect_to(new_user_session_path)
      get root_path
      expect(response).to redirect_to(new_user_session_path)
    end

    it "requires login again for a client's direct link after logout" do
      sign_in create(:completed_client)
      delete destroy_user_session_path

      get client_calendar_path
      expect(response).to redirect_to(new_user_session_path)
    end

    it "does not log out through a GET request" do
      sign_in create(:trainer)
      get trainer_calendar_path
      expect(response).to have_http_status(:ok)

      get "/users/sign_out"
      expect(response).to have_http_status(:not_found)
      get trainer_calendar_path
      expect(response).to have_http_status(:ok)
    end
  end

  describe "root (DESIGN.md 6.2)" do
    it "redirects to login when logged out and to the role calendar when logged in" do
      get root_path
      expect(response).to redirect_to(new_user_session_path)

      sign_in create(:trainer)
      get root_path
      expect(response).to redirect_to(trainer_calendar_path)
    end

    it "redirects a client to the client calendar" do
      sign_in create(:completed_client)
      get root_path
      expect(response).to redirect_to(client_calendar_path)
    end
  end

  describe "rate limits (DESIGN.md 5.6)" do
    let!(:trainer) { create(:trainer, email: "trener@example.com") }

    it "limits 5 attempts per 3 minutes per submitted email, then recovers" do
      5.times { log_in("trener@example.com", "Zle-heslo-123") }
      expect(response).to have_http_status(:unprocessable_content)

      log_in("trener@example.com")
      expect(response).to have_http_status(:too_many_requests)
      expect(response.body).to include("Príliš veľa pokusov. Skúste to znova o niekoľko minút.")

      # the limit is per email, another account is not affected
      create(:trainer, email: "druhy@example.com")
      log_in("druhy@example.com")
      expect(response).to redirect_to(trainer_calendar_path)

      travel 3.minutes + 1.second do
        log_in("trener@example.com")
        expect(response).to redirect_to(trainer_calendar_path)
      end
    end

    it "counts emails case-insensitively" do
      5.times { |i| log_in(i.even? ? "TRENER@example.com" : "trener@example.com", "Zle-heslo-123") }
      log_in("trener@Example.com")
      expect(response).to have_http_status(:too_many_requests)
    end

    it "limits 10 attempts per 3 minutes per IP, then recovers" do
      10.times { |i| log_in("nikto#{i}@example.com") }
      expect(response).to have_http_status(:unprocessable_content)

      log_in("nikto11@example.com")
      expect(response).to have_http_status(:too_many_requests)

      travel 3.minutes + 1.second do
        log_in("trener@example.com")
        expect(response).to redirect_to(trainer_calendar_path)
      end
    end
  end

  it "keeps CSRF protection enabled for login (DESIGN.md 5.7)" do
    create(:trainer, email: "trener@example.com")
    original = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true

    log_in("trener@example.com")
    expect(response).to have_http_status(:unprocessable_content)
    get trainer_calendar_path
    expect(response).to redirect_to(new_user_session_path)
  ensure
    ActionController::Base.allow_forgery_protection = original
  end
end
