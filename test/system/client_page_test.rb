require "application_system_test_case"

class ClientPageTest < ApplicationSystemTestCase
  test "find a client, save their details, and start a ticket for them" do
    sign_in_via_form(users(:agent))
    click_link "Clients"
    fill_in "Search clients", with: "client-fixture"
    click_button "Search"
    click_link users(:client).email

    fill_in "Name", with: "Dana Reyes"
    fill_in "Phone", with: "602-555-0147"
    fill_in "Private notes", with: "Closed Fridays"
    click_button "Save"
    assert_text "Saved."
    assert_selector "h1", text: "Dana Reyes"
    assert_field "Private notes", with: "Closed Fridays"

    click_link "Open a ticket for them"
    assert_field "client_email", with: users(:client).email
  end
end
