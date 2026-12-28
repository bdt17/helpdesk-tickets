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

# When a page is replaced while Capybara is reading it, Chrome 158 can answer
# with a generic UnknownError ("Node with given id does not belong to the
# document") instead of a stale element error. Capybara retries the stale
# kind until its wait time runs out; treat this one message the same way.
module ChromePageSwapRetry
  private

  def catch_error?(error, errors = nil)
    super || (error.is_a?(Selenium::WebDriver::Error::UnknownError) &&
      error.message.include?("does not belong to the document"))
  end
end
Capybara::Node::Base.prepend(ChromePageSwapRetry)

# Find fields by aria-label too (e.g. the row checkboxes in tables).
Capybara.enable_aria_label = true

class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  # CHROME_BIN picks the browser, e.g. where only the Chromium snap is installed:
  #   CHROME_BIN=/snap/chromium/current/usr/lib/chromium-browser/chrome bin/rails test:system
  driven_by :selenium, using: :headless_chrome, screen_size: [ 1400, 1400 ] do |options|
    options.binary = ENV["CHROME_BIN"] if ENV["CHROME_BIN"].present?
  end

  private

  def sign_in_via_form(user)
    visit new_user_session_path
    fill_in "Email", with: user.email
    fill_in "Password", with: "password1234"
    click_button "Log In"
    if user.two_factor_enabled?
      # Staff fixtures have 2FA on: the password step leads to the code step.
      assert_text "Two-factor sign-in"
      fill_in "Code", with: ROTP::TOTP.new(user.otp_secret).now
      click_button "Verify"
    end
    # Wait for the sign-in to actually land before the caller's next
    # visit - otherwise that visit can race the form submission, arrive
    # without the session cookie, and get bounced back to the login page.
    assert_text "Welcome, #{user.email}"
  end
end
