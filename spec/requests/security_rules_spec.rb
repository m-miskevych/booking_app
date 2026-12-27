require "rails_helper"

# DESIGN.md 5.7: rules that must not be relaxed.
RSpec.describe "Security rules", type: :request do
  it "filters passwords and tokens from the logs" do
    filter = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters)
    params = {
      "password" => "a", "password_confirmation" => "b", "token" => "c",
      "invitation_token" => "d", "reset_password_token" => "e", "user" => { "password" => "f" }
    }

    expect(filter.filter(params).values.flat_map { |v| v.is_a?(Hash) ? v.values : v }).to all(eq("[FILTERED]"))
  end

  it "never skips CSRF verification in any controller" do
    sources = Rails.root.glob("app/controllers/**/*.rb").map(&:read).join("\n")

    expect(sources).not_to match(/skip_(forgery_protection|before_action\s+:verify_authenticity_token)/)
    expect(sources).not_to match(/protect_from_forgery[^\n]*(null_session|:null)/)
  end

  it "keeps the session cookie httponly with SameSite=Lax" do
    options = Rails.application.config.session_options

    expect(options).to include(httponly: true, same_site: :lax, key: "_booking_app_session")
    expect(options[:expire_after]).to be_nil
  end

  # Every logger at debug level, so mailer bodies, views and controllers are all covered.
  # Invitation emails (step 4) go through the same ActionMailer log subscriber.
  describe "logs during password recovery" do
    around do |example|
      io = StringIO.new
      logger = ActiveSupport::Logger.new(io)
      logger.level = Logger::DEBUG
      targets = [ Rails, ActionController::Base, ActionMailer::Base, ActionView::Base, ActiveRecord::Base ]
      originals = targets.map { |t| t.logger }
      targets.each { |t| t.logger = logger }
      @log = io
      example.run
    ensure
      targets.zip(originals).each { |t, l| t.logger = l }
    end

    it "never contains the raw reset token or its quoted-printable form" do
      trainer = create(:trainer)
      ActionMailer::Base.deliveries.clear

      post user_password_path, params: { user: { email: trainer.email } }
      mail = ActionMailer::Base.deliveries.last
      token = mail.html_part.decoded[/reset_password_token=([^"&\s]+)/, 1]
      expect(token).to be_present
      expect(mail.encoded).to include("reset_password_token=3D")

      get edit_user_password_path(reset_password_token: token)
      put user_password_path, params: { user: {
        reset_password_token: token, password: "Nove-heslo-2026", password_confirmation: "Nove-heslo-2026"
      } }

      log = @log.string
      expect(log).to include("Delivered mail")
      expect(log).to include("reset_password_token")
      expect(log).not_to include(token)
      # Quoted-printable bodies wrap lines with "=\n", so also check without soft line breaks.
      expect(log.gsub("=\n", "")).not_to include(token)
      expect(log).not_to include("reset_password_token=3D")
      expect(log).not_to include("Nove-heslo-2026")
    end
  end
end
