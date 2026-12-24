require "application_system_test_case"

class LeadsTest < ApplicationSystemTestCase
  test "select all moves every lead to the Spam tab" do
    sign_in_via_form(users(:admin))
    visit leads_path
    assert_button "Apply", disabled: true

    check "Select all leads on this page"
    assert_text "2 selected"
    uncheck "Select lead from Wendy Won"
    assert_text "1 selected"
    check "Select all leads on this page"
    click_button "Apply"

    assert_text "2 leads marked spam."
    assert_no_text "Pat Prospect"
    visit leads_path(status: "spam")
    assert_text "Pat Prospect"
  end
end
