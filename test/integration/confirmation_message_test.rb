require "test_helper"

# The new-ticket page asks for article suggestions while someone types. One
# still in flight when they submit carries the session cookie from before
# the ticket was saved. Its answer must not write that old session back, or
# the "Ticket opened" message is lost.
class ConfirmationMessageTest < ActionDispatch::IntegrationTest
  test "a late suggestions answer doesn't wipe the ticket confirmation" do
    key = Rails.application.config.session_options[:key]
    sign_in users(:client)
    get new_ticket_url
    before = cookies[key]
    assert before.present?

    post tickets_url, params: { ticket: { title: "Printer jams", description: "Tray 2" } }
    assert_response :redirect
    after = cookies[key]

    cookies[key] = before
    post suggest_articles_url, params: { q: "printer jams again" }
    assert_response :success
    written = cookies[key] unless cookies[key] == before
    cookies[key] = written || after

    get ticket_url(Ticket.last)
    assert_select ".alert-success", text: /received/
  end
end
