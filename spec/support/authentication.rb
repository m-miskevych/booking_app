RSpec.configure do |config|
  config.include Devise::Test::IntegrationHelpers, type: :request
  config.include Devise::Test::IntegrationHelpers, type: :system
  config.include Devise::Test::ControllerHelpers, type: :controller
  config.include ActiveSupport::Testing::TimeHelpers

  # Rate limit counters live in one in-process store (DESIGN.md 5.6).
  config.before { RateLimits::STORE.clear }
  config.after { travel_back }
end
