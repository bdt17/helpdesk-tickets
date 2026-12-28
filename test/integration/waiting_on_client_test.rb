require "test_helper"

class WaitingOnClientTest < ActionDispatch::IntegrationTest
  include ActiveSupport::Testing::TimeHelpers
  include ActionMailer::TestHelper

  MONDAY = ActiveSupport::TimeZone["Arizona"].local(2026, 12, 21, 10, 0)

  setup do
    travel_to MONDAY
    @ticket = Ticket.create!(title: "VPN drops", user: users(:client), assignee: users(:agent), status: :in_progress)
    ActionMailer::Base.deliveries.clear
  end

  def ask(**extra)
    sign_in users(:agent)
    perform_enqueued_jobs do
      post ticket_comments_url(@ticket), params: { comment: { body: "Which router is it?" }, waiting_on_client: "1" }.merge(extra)
    end
    @ticket.reload
  end

  def run_job
    ActionMailer::Base.deliveries.clear
    perform_enqueued_jobs { WaitingOnClientJob.perform_now }
    ActionMailer::Base.deliveries
  end

  test "asking pauses the ticket, tells the client, and takes it off staff's list" do
    ask
    assert @ticket.waiting?
    mail = ActionMailer::Base.deliveries.sole
    assert_equal [ users(:client).email ], mail.to
    assert_match "We need your answer to continue", mail.text_part.body.to_s

    get tickets_url(status: "unresolved")
    assert_no_match "VPN drops", response.body
    get tickets_url(status: "waiting")
    assert_match "VPN drops", response.body
    assert_match "Waiting on client", response.body
    get dashboard_url
    assert_match "waiting on the client", response.body
  end

  test "the client sees it's their turn, and their reply hands it back with the deadline moved" do
    due = @ticket.due_at
    ask
    sign_out :user
    travel 3.days
    sign_in users(:client)
    get dashboard_url
    assert_match "waiting for your answer", response.body
    get tickets_url(status: "unresolved")
    assert_match "Waiting on you", response.body
    get ticket_url(@ticket)
    assert_match "We need your answer to continue", response.body
    assert_select "input[name=waiting_on_client]", 0

    post ticket_comments_url(@ticket), params: { comment: { body: "The blue one" }, waiting_on_client: "1" }
    @ticket.reload
    assert @ticket.in_progress?
    assert_nil @ticket.waiting_since
    assert_in_delta due + 3.days, @ticket.due_at, 5
  end

  test "a medium ticket gets a deadline too, though medium is the default" do
    assert_in_delta 3.days.from_now, @ticket.due_at, 5
  end

  test "an unassigned ticket comes back as open" do
    @ticket.update!(assignee: nil, status: :waiting)
    @ticket.comments.create!(user: users(:client), body: "Hi")
    assert @ticket.reload.open?
  end

  test "a waiting ticket is never overdue" do
    ask
    travel 30.days
    assert_not @ticket.overdue?
    assert_not_includes Ticket.overdue, @ticket
  end

  test "the client gets one reminder after 2 days, with the question in it" do
    ask
    travel 1.day
    assert_empty run_job
    travel 1.day
    mail = run_job.sole
    assert_equal [ users(:client).email ], mail.to
    assert_match "Which router is it?", mail.text_part.body.to_s
    travel 1.hour
    assert_empty run_job
  end

  test "after 7 days it goes back to staff" do
    ask
    travel 7.days
    mail = run_job.sole
    assert_equal [ users(:agent).email ], mail.to
    assert_match "No answer from the client", mail.subject
    assert @ticket.reload.in_progress?
    assert_empty run_job
  end

  test "nothing is sent outside business hours" do
    ask
    travel_to MONDAY + 5.days # Saturday
    assert_empty run_job
  end

  test "asking again restarts the wait and allows a new reminder" do
    ask
    travel 2.days
    run_job
    @ticket.reload.comments.create!(user: users(:client), body: "Not sure")
    ask
    assert_nil @ticket.waiting_reminded_at
    assert_in_delta Time.current, @ticket.waiting_since, 5
  end

  test "a resolved ticket can't be paused, and resolving a paused one sends no reminder" do
    @ticket.update!(status: :resolved)
    ask
    assert @ticket.resolved?
    @ticket.update!(status: :waiting)
    @ticket.update!(status: :resolved)
    travel 3.days
    assert_empty run_job
  end
end
