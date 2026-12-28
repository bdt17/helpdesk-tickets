require "application_system_test_case"

# In a real browser, because Turbo decides whether the codes page shows.
class TwoFactorTest < ApplicationSystemTestCase
  test "making new backup codes shows them" do
    agent = users(:agent)
    sign_in_via_form(agent)
    visit two_factor_setup_path
    # Signing in used the current code, and each code works only once.
    fill_in "Authenticator code", with: ROTP::TOTP.new(agent.otp_secret).at(Time.now + 30)
    click_button "Make new codes"

    assert_text "Save your backup codes"
    assert_selector ".backup-code", count: 10
  end

  test "turning on two-factor shows the backup codes" do
    agent = users(:agent)
    agent.reset_two_factor!
    visit new_user_session_path
    fill_in "Email", with: agent.email
    fill_in "Password", with: "password1234"
    click_button "Log In"

    key = find("code.user-select-all").text.delete(" ")
    fill_in "Authenticator code", with: ROTP::TOTP.new(key).now
    click_button "Turn on"

    assert_text "Save your backup codes"
    assert_selector ".backup-code", count: 10
  end
end
