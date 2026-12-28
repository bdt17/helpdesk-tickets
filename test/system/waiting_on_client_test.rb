require "application_system_test_case"

class WaitingOnClientSystemTest < ApplicationSystemTestCase
  test "staff ask a question and the ticket waits for the client" do
    ticket = Ticket.create!(title: "VPN drops", user: users(:client), assignee: users(:agent))
    sign_in_via_form(users(:agent))
    visit ticket_path(ticket)
    fill_in "Add a comment", with: "Which router is it?"
    check "I need the client's answer (pauses the ticket)"
    click_button "Post comment"

    assert_text "Comment added."
    assert_text "Waiting on client"
    assert_no_field "I need the client's answer (pauses the ticket)"
  end
end
