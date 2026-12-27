require "rails_helper"

RSpec.describe "Password recovery", type: :request do
  let(:old_password) { "Heslo-12345678" }
  let(:new_password) { "Nove-heslo-2026" }
  let(:generic_text) { "Ak existuje účet s touto e-mailovou adresou, poslali sme na ňu odkaz na obnovenie hesla." }
  let(:invalid_link_text) { "Odkaz na obnovenie hesla je neplatný alebo jeho platnosť vypršala." }

  def request_reset(email)
    post user_password_path, params: { user: { email: email } }
  end

  def mails = ActionMailer::Base.deliveries

  # Requests a reset for the user and returns the raw token from the email link.
  def issue_token(user)
    mails.clear
    request_reset(user.email)
    mails.last.html_part.decoded[/reset_password_token=([^"&\s]+)/, 1]
  end

  def submit_new_password(token, password = new_password, confirmation = password)
    put user_password_path, params: { user: {
      reset_password_token: token, password: password, password_confirmation: confirmation
    } }
  end

  before { ActionMailer::Base.deliveries.clear }

  describe "request (SPEC 19.1)" do
    it "offers the forgotten password form with an email field" do
      get new_user_password_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Zabudnuté heslo", "E-mail")
    end

    it "sends a link to the current email of an existing trainer" do
      trainer = create(:trainer, email: "trener@example.com")
      request_reset("trener@example.com")

      expect(response).to redirect_to(new_user_session_path)
      follow_redirect!
      expect(response.body).to include(generic_text)
      expect(mails.size).to eq(1)
      expect(mails.last.to).to eq([ trainer.email ])
      expect(mails.last.html_part.decoded).to include("/users/password/edit?reset_password_token=")
    end

    it "sends a link to a completed client" do
      client = create(:completed_client)
      request_reset(client.email)
      expect(mails.map(&:to)).to eq([ [ client.email ] ])
    end

    it "sends the link to the changed login email, not to the old one" do
      client = create(:completed_client, email: "stary@example.com")
      client.update!(email: "novy@example.com")

      request_reset("stary@example.com")
      expect(mails).to be_empty
      request_reset("novy@example.com")
      expect(mails.map(&:to)).to eq([ [ "novy@example.com" ] ])
    end

    it "matches the email case-insensitively and ignoring spaces" do
      create(:trainer, email: "trener@example.com")
      request_reset("  TRENER@example.com ")
      expect(mails.size).to eq(1)
    end

    it "sends a link to a deactivated completed client" do
      client = create(:deactivated_client)
      request_reset(client.email)
      expect(mails.size).to eq(1)
    end

    it "gives the same generic response and sends nothing for an unknown email" do
      request_reset("nikto@example.com")

      expect(response).to redirect_to(new_user_session_path)
      follow_redirect!
      expect(response.body).to include(generic_text)
      expect(mails).to be_empty
    end

    it "sends nothing to an incomplete client, so recovery cannot bypass the invitation" do
      [ create(:incomplete_client), create(:client_with_valid_invitation), create(:client_with_expired_invitation) ].each do |client|
        request_reset(client.email)

        expect(response).to redirect_to(new_user_session_path)
        expect(client.reload.reset_password_token).to be_nil
      end
      expect(mails).to be_empty
    end

    it "keeps the generic response when sending fails and does not log the token" do
      trainer = create(:trainer)
      allow(Rails.logger).to receive(:error)
      allow_any_instance_of(Mail::Message).to receive(:deliver).and_raise(Net::SMTPServerBusy.new("busy"))

      request_reset(trainer.email)

      expect(response).to redirect_to(new_user_session_path)
      expect(Rails.logger).to have_received(:error).with(a_string_matching(/could not be sent/)) do |message|
        expect(message).not_to include(trainer.reload.reset_password_token.to_s)
      end
    end
  end

  describe "opening the link and setting a new password (SPEC 19.2)" do
    let!(:trainer) { create(:trainer) }

    it "shows the new password form with hints for a valid token without consuming it" do
      token = issue_token(trainer)

      2.times do
        get edit_user_password_path(reset_password_token: token)
        expect(response).to have_http_status(:ok)
        expect(response.body).to include("Nové heslo", "aspoň 12 znakov")
      end
      submit_new_password(token)
      expect(response).to redirect_to(new_user_session_path)
    end

    it "changes the password: the new one works, the old one does not, the link cannot be reused" do
      token = issue_token(trainer)
      submit_new_password(token)

      expect(response).to have_http_status(:see_other)
      follow_redirect!
      expect(response.body).to include("Heslo bolo zmenené.")
      expect(trainer.reload.valid_password?(new_password)).to be(true)
      expect(trainer.valid_password?(old_password)).to be(false)
      # after recovery the user logs in normally
      get trainer_calendar_path
      expect(response).to redirect_to(new_user_session_path)

      submit_new_password(token, "Dalsie-heslo-2026")
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include(invalid_link_text)
      expect(trainer.reload.valid_password?(new_password)).to be(true)

      get edit_user_password_path(reset_password_token: token)
      expect(response.body).to include(invalid_link_text)
    end

    it "keeps the link valid after a failed submission and does not extend the expiry" do
      start = Time.zone.local(2026, 12, 28, 10, 0, 0)
      travel_to(start)
      token = issue_token(trainer)
      sent_at = trainer.reload.reset_password_sent_at

      travel_to(start + 10.minutes)
      submit_new_password(token, "slabe")
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Heslo musí mať aspoň 12 znakov.", token)
      expect(trainer.reload.reset_password_sent_at).to eq(sent_at)

      submit_new_password(token, new_password, "Ina-hodnota-2026")
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Potvrdenie hesla sa nezhoduje s heslom.")
      expect(trainer.reload.reset_password_sent_at).to eq(sent_at)

      travel_to(start + 14.minutes)
      get edit_user_password_path(reset_password_token: token)
      expect(response).to have_http_status(:ok)

      # 15:00 after the original send, i.e. 5 minutes after the failed attempts: still invalid.
      travel_to(start + 15.minutes)
      submit_new_password(token)
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include(invalid_link_text)
      expect(trainer.reload.valid_password?(new_password)).to be(false)
    ensure
      travel_back
    end

    it "is valid just before 15 minutes and invalid at 15 minutes" do
      start = Time.zone.local(2026, 12, 28, 10, 0, 0)
      travel_to(start)
      token = issue_token(trainer)

      travel_to(start + 15.minutes - 1.second)
      get edit_user_password_path(reset_password_token: token)
      expect(response).to have_http_status(:ok)

      travel_to(start + 15.minutes)
      get edit_user_password_path(reset_password_token: token)
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include(invalid_link_text)

      submit_new_password(token)
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include(invalid_link_text)
      expect(trainer.reload.valid_password?(old_password)).to be(true)
    end

    it "offers a new request for an invalid link and changes nothing" do
      get edit_user_password_path(reset_password_token: "neplatny-token")

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include(invalid_link_text, "Požiadať o nový odkaz")
      expect(response.body).to include(%(href="#{new_user_password_path}"))

      submit_new_password("neplatny-token")
      expect(response.body).to include(invalid_link_text)
      expect(trainer.reload.valid_password?(old_password)).to be(true)
    end

    [ "missing", "empty" ].each do |kind|
      it "shows the invalid-link page when the token is #{kind}" do
        get kind == "missing" ? edit_user_password_path : edit_user_password_path(reset_password_token: "")

        expect(response).to have_http_status(:unprocessable_content)
        expect(response.body).to include(invalid_link_text, "Požiadať o nový odkaz")
        expect(response.body).to include(%(href="#{new_user_password_path}"))
      end
    end

    it "invalidates an older link when a newer one is requested" do
      old_token = issue_token(trainer)
      new_token = issue_token(trainer)

      submit_new_password(old_token)
      expect(response.body).to include(invalid_link_text)
      submit_new_password(new_token)
      expect(response).to redirect_to(new_user_session_path)
    end

    it "does not reactivate a deactivated client, who still cannot log in" do
      client = create(:deactivated_client)
      token = issue_token(client)
      submit_new_password(token)
      expect(response).to redirect_to(new_user_session_path)

      expect(client.reload).not_to be_active
      post user_session_path, params: { user: { email: client.email, password: new_password } }
      follow_redirect! if response.redirect?
      expect(response.body).to include("Váš prístup bol deaktivovaný. Kontaktujte svojho trénera.")
      get client_calendar_path
      expect(response).to redirect_to(new_user_session_path)
    end

    it "works for a completed client" do
      client = create(:completed_client)
      token = issue_token(client)
      submit_new_password(token)
      expect(client.reload.valid_password?(new_password)).to be(true)
    end
  end

  describe "password rules (SPEC 17.1)" do
    let!(:trainer) { create(:trainer) }

    def messages
      Nokogiri::HTML(response.body).css("ul.text-red-700 li").map(&:text)
    end

    it "rejects 11 characters with exactly one length message" do
      submit_new_password(issue_token(trainer), "Abcdefgh-12")
      expect(messages).to eq([ "Heslo musí mať aspoň 12 znakov." ])
    end

    it "accepts 12 and 128 characters and rejects 129" do
      token = issue_token(trainer)
      long = "A1-#{'a' * 126}"
      submit_new_password(token, long)
      expect(messages).to eq([ "Heslo môže mať najviac 128 znakov." ])

      submit_new_password(token, "A1-#{'a' * 125}")
      expect(response).to have_http_status(:see_other)

      token = issue_token(trainer)
      submit_new_password(token, "Abcdefghi-12")
      expect(response).to have_http_status(:see_other)
    end

    it "rejects a missing uppercase letter, digit and special character, each on its own" do
      token = issue_token(trainer)
      {
        "abcdefghi-12" => "Heslo musí obsahovať aspoň jedno veľké písmeno.",
        "Abcdefghij-kl" => "Heslo musí obsahovať aspoň jednu číslicu.",
        "Abcdefghijk12" => "Heslo musí obsahovať aspoň jeden špeciálny znak."
      }.each do |password, message|
        submit_new_password(token, password)
        expect(messages).to eq([ message ])
      end
    end

    it "shows all unmet rules at once without English attribute names" do
      submit_new_password(issue_token(trainer), "abc")

      expect(messages.size).to eq(4)
      expect(response.body).not_to match(/Password|Reset password token/)
    end
  end

  describe "rate limits (DESIGN.md 5.6)" do
    it "limits requests to 3 per hour per submitted email" do
      3.times { request_reset("trener@example.com") }
      request_reset("TRENER@example.com")
      expect(response).to have_http_status(:too_many_requests)
      expect(response.body).to include("Príliš veľa pokusov. Skúste to znova o niekoľko minút.")

      request_reset("iny@example.com")
      expect(response).to redirect_to(new_user_session_path)

      travel 61.minutes do
        request_reset("trener@example.com")
        expect(response).to redirect_to(new_user_session_path)
      end
    end

    it "limits requests to 5 per hour per IP" do
      5.times { |i| request_reset("osoba#{i}@example.com") }
      request_reset("osoba6@example.com")
      expect(response).to have_http_status(:too_many_requests)

      travel 61.minutes do
        request_reset("osoba6@example.com")
        expect(response).to redirect_to(new_user_session_path)
      end
    end

    it "limits password changes to 10 per 3 minutes per IP" do
      10.times { submit_new_password("neplatny") }
      expect(response).to have_http_status(:unprocessable_content)

      submit_new_password("neplatny")
      expect(response).to have_http_status(:too_many_requests)

      travel 3.minutes + 1.second do
        submit_new_password("neplatny")
        expect(response).to have_http_status(:unprocessable_content)
      end
    end
  end

  it "keeps CSRF protection enabled for recovery (DESIGN.md 5.7)" do
    trainer = create(:trainer)
    original = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true

    request_reset(trainer.email)
    expect(response).to have_http_status(:unprocessable_content)
    expect(mails).to be_empty
  ensure
    ActionController::Base.allow_forgery_protection = original
  end
end
