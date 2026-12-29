require "rails_helper"
require "open3"
require "json"

# DESIGN.md step 10: production is configured but never deployed (D12). The check boots the
# application in a separate production process, so no development or test setting leaks in.
RSpec.describe "Production configuration" do
  let(:script) { <<~RUBY }
    c = Rails.application.config
    puts JSON.generate(
      force_ssl: c.force_ssl,
      log_level: c.log_level,
      delivery_method: c.action_mailer.delivery_method,
      raise_delivery_errors: c.action_mailer.raise_delivery_errors,
      smtp: c.action_mailer.smtp_settings.slice(:address, :port, :user_name, :password, :authentication),
      url_options: c.action_mailer.default_url_options,
      filtered: %i[password password_confirmation token invitation_token reset_password_token].all? { |k| c.filter_parameters.include?(k) },
      dev_gems: %w[LetterOpener Dotenv RSpec FactoryBot Foreman].select { |n| Object.const_defined?(n) },
      queue_adapter: c.active_job.queue_adapter.to_s
    )
  RUBY

  def production_config(env = {})
    base = { "RAILS_ENV" => "production", "SECRET_KEY_BASE_DUMMY" => "1", "WEB_CONCURRENCY" => nil,
             "APP_HOST" => nil, "APP_PROTOCOL" => nil, "SMTP_ADDRESS" => nil, "SMTP_PORT" => nil,
             "SMTP_USERNAME" => nil, "SMTP_PASSWORD" => nil }
    out, err, status = Open3.capture3(base.merge(env), "bin/rails", "runner", script, chdir: Rails.root.to_s)
    expect(status).to be_success, err
    JSON.parse(out.lines.last)
  end

  it "forces HTTPS, logs at info, sends through Brevo SMTP from the environment and loads no development gems" do
    config = production_config(
      "APP_HOST" => "app.example.org", "SMTP_USERNAME" => "user", "SMTP_PASSWORD" => "secret"
    )

    expect(config).to include(
      "force_ssl" => true, "log_level" => "info", "delivery_method" => "smtp",
      "raise_delivery_errors" => true, "filtered" => true, "dev_gems" => []
    )
    expect(config["smtp"]).to eq(
      "address" => "smtp-relay.brevo.com", "port" => 587, "user_name" => "user",
      "password" => "secret", "authentication" => "plain"
    )
    expect(config["url_options"]).to eq("host" => "app.example.org", "protocol" => "https")
    expect(config["queue_adapter"]).not_to match(/solid|sidekiq|resque|delayed/)
  end

  it "runs a single Puma process: threads only, no workers configured" do
    puma = Rails.root.join("config/puma.rb").read
    expect(puma.lines.grep_v(/^\s*#/).join).not_to match(/\bworkers\b|WEB_CONCURRENCY|preload_app/)
  end

  it "refuses to boot without APP_HOST outside the asset build" do
    _out, err, status = Open3.capture3(
      { "RAILS_ENV" => "production", "SECRET_KEY_BASE" => "x" * 64, "APP_HOST" => nil, "SECRET_KEY_BASE_DUMMY" => nil },
      "bin/rails", "runner", "1", chdir: Rails.root.to_s
    )
    expect(status).not_to be_success
    expect(err).to include("APP_HOST is required")
  end
end
