require "test_helper"

# Staff logging a ticket for a client who phoned.
class TicketForClientTest < ActionDispatch::IntegrationTest
  include ActionMailer::TestHelper

  def file(email, title: "Printer jam", **ticket)
    post tickets_url, params: { client_email: email, ticket: { title: title, description: "Tray 2 jams" }.merge(ticket) }
  end

  def mail_to(email)
    ActionMailer::Base.deliveries.select { |m| m.to == [ email ] }
  end

  test "a ticket for an existing client belongs to them and emails them once" do
    sign_in users(:agent)
    assert_no_difference("User.count") { perform_enqueued_jobs { file(" Client-Fixture@example.com ", priority: "low") } }

    ticket = Ticket.order(:id).last
    assert_equal [ users(:client), users(:agent), "low" ], [ ticket.user, ticket.opened_by, ticket.priority ]
    mails = mail_to(users(:client).email)
    assert_equal 1, mails.size
    assert_equal "We opened ticket ##{ticket.id} for you: Printer jam", mails.first.subject
    assert_match "Tray 2 jams", mails.first.text_part.body.to_s
    assert_no_match "reset_password_token", mails.first.text_part.body.to_s

    get ticket_url(ticket)
    assert_match "logged by #{users(:agent).email}", response.body
  end

  test "a new caller gets a client account and a working link to set a password" do
    sign_in users(:agent)
    assert_difference("User.count", 1) { perform_enqueued_jobs { file("caller@example.com") } }
    caller = User.find_by!(email: "caller@example.com")
    assert caller.client? && caller.invitation_pending?
    assert_equal caller, Ticket.order(:id).last.user

    link = mail_to(caller.email).sole.text_part.body.to_s[%r{http\S+reset_password_token=\S+}]
    token = Rack::Utils.parse_query(URI(link).query)["reset_password_token"]
    sign_out users(:agent)
    put user_password_url, params: { user: { reset_password_token: token, password: "newpass12345", password_confirmation: "newpass12345" } }
    assert_not caller.reload.invitation_pending?
    get ticket_url(Ticket.order(:id).last)
    assert_response :success
  end

  test "a second ticket before they set a password sends a fresh link" do
    sign_in users(:agent)
    perform_enqueued_jobs { 2.times { file("caller@example.com") } }
    assert_equal 1, User.where(email: "caller@example.com").count
    assert(mail_to("caller@example.com").all? { |m| m.text_part.body.to_s.include?("reset_password_token") })
  end

  test "nothing is saved or sent when the ticket or the email is bad" do
    sign_in users(:agent)
    assert_no_difference [ "User.count", "Ticket.count" ] do
      assert_no_enqueued_emails do
        file("caller@example.com", title: "")
        assert_response :unprocessable_entity
        assert_select "input[name=client_email][value=?]", "caller@example.com"
        file("not-an-email")
        assert_response :unprocessable_entity
        assert_match "Client email is invalid", response.body
      end
    end
  end

  test "staff and disabled accounts are refused" do
    sign_in users(:agent)
    users(:client).disabled!
    assert_no_difference "Ticket.count" do
      file(users(:admin).email)
      assert_match "is a staff account", response.body
      file(users(:client).email)
      assert_match "is disabled", response.body
    end
  end

  test "blank or own email means the staff member's own ticket" do
    sign_in users(:agent)
    [ "", users(:agent).email ].each do |email|
      file(email)
      assert_equal [ users(:agent), nil ], Ticket.order(:id).last.then { |t| [ t.user, t.opened_by ] }
    end
  end

  test "clients can't file as someone else and don't see the field" do
    sign_in users(:client)
    get new_ticket_url
    assert_select "input[name=client_email]", 0
    file("victim@example.com", opened_by_id: users(:admin).id)
    assert_equal [ users(:client), nil ], Ticket.order(:id).last.then { |t| [ t.user, t.opened_by ] }
    assert_not User.exists?(email: "victim@example.com")
  end

  test "someone who logged a ticket counts as having history" do
    Ticket.create!(title: "Call", user: users(:client), opened_by: users(:agent))
    assert_not users(:agent).unused?
    assert_includes User.ids_with_history, users(:agent).id
  end
end
