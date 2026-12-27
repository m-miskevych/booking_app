# Capybara 3.40 resets Chrome with Storage.clearDataForOrigin(origin: "*"), which
# recent Chrome versions reject ("* is not a valid URL"). Clear the cookies
# through the Network domain instead; everything else in the reset is unchanged.
module CapybaraChromeResetFix
  def execute_cdp(cmd, **params)
    if cmd == "Storage.clearDataForOrigin" && params[:origin] == "*"
      super("Network.clearBrowserCookies")
    else
      super
    end
  end
end

Capybara::Selenium::Driver::ChromeDriver.prepend(CapybaraChromeResetFix)
