require "application_system_test_case"

class TicketForClientSystemTest < ApplicationSystemTestCase
  test "staff log a ticket for a client who called" do
    sign_in_via_form(users(:agent))
    visit new_ticket_path
    fill_in "Client's email", with: "caller@example.com"
    fill_in "Summary", with: "Front desk printer jams"
    fill_in "Details", with: "Called at 9:15. Tray 2 jams on every page."
    click_button "Submit ticket"

    assert_text "opened for caller@example.com. We've emailed them with a link to set their password."
    assert_text "logged by #{users(:agent).email}"
  end
end
