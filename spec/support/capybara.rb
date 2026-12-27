require "capybara/rspec"
require "selenium/webdriver"

Capybara.register_driver :headless_chrome_mobile do |app|
  options = Selenium::WebDriver::Chrome::Options.new
  options.add_argument("--headless=new")
  options.add_argument("--no-sandbox")
  options.add_argument("--disable-gpu")
  options.add_argument("--window-size=375,812")
  Capybara::Selenium::Driver.new(app, browser: :chrome, options: options)
end

Capybara.register_driver :headless_chrome_desktop do |app|
  options = Selenium::WebDriver::Chrome::Options.new
  options.add_argument("--headless=new")
  options.add_argument("--no-sandbox")
  options.add_argument("--disable-gpu")
  options.add_argument("--window-size=1280,800")
  Capybara::Selenium::Driver.new(app, browser: :chrome, options: options)
end

Capybara.server_host = "127.0.0.1"
Capybara.javascript_driver = :headless_chrome_desktop
Capybara.save_path = Rails.root.join("tmp/screenshots").to_s

RSpec.configure do |config|
  config.before(:each, type: :system) do
    driven_by :headless_chrome_desktop
  end

  config.before(:each, type: :system, mobile: true) do
    driven_by :headless_chrome_mobile
  end
end
