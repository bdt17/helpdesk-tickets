require "application_system_test_case"

class RecurringTicketsSystemTest < ApplicationSystemTestCase
  test "set up a repeating ticket from a client's page" do
    sign_in_via_form(users(:agent))
    visit client_path(users(:client))
    click_link "Add"
    assert_select "Client", selected: users(:client).email
    fill_in "Summary", with: "Check backups"
    click_button "Set up"

    assert_text "Set up. The first ticket opens on"
    assert_selector "li", text: /Check backups.*Monthly/m
  end
end
