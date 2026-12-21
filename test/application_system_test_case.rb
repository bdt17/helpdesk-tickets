require "test_helper"
require "capybara/selenium/driver"

# Capybara 3.40's Chrome reset! ends with
#   Storage.clearDataForOrigin(origin: "*")
# and Chrome 158+ rejects "*" as "not a valid URL", so every system test
# errored in teardown even after passing. When Chrome refuses the
# wildcard, clear cookies through the supported CDP call instead (each
# test signs in fresh, so cookies are what has to go between tests).
# Drop this once a Capybara release fixes reset! for current Chrome.
module ChromeWildcardStorageClearFix
  private

  def execute_cdp(cmd, params = {})
    super
  rescue Selenium::WebDriver::Error::InvalidArgumentError
    raise unless cmd == "Storage.clearDataForOrigin" && params[:origin] == "*"

    super("Network.clearBrowserCookies")
  end
end
Capybara::Selenium::Driver::ChromeDriver.prepend(ChromeWildcardStorageClearFix)

class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 1400, 1400 ]
end
