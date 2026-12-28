require "test_helper"

class RecurringTicketsTest < ActionDispatch::IntegrationTest
  include ActiveSupport::Testing::TimeHelpers
  include ActionMailer::TestHelper

  ZONE = ActiveSupport::TimeZone["Arizona"]

  setup do
    travel_to ZONE.local(2027, 1, 31, 9, 0)
    ActionMailer::Base.deliveries.clear
  end

  def build(**attrs)
    RecurringTicket.create!({ title: "Check backups", client: users(:client), created_by: users(:agent), frequency: "monthly", next_on: Date.new(2027, 1, 31) }.merge(attrs))
  end

  def run_job
    perform_enqueued_jobs { RecurringTicketsJob.perform_now }
  end

  test "opens one ticket for the client on the day, emails staff only, and moves on" do
    recurring = build(assignee: users(:agent), priority: "low", category: "software", description: "Restore one file")
    assert_difference("Ticket.count", 1) { 2.times { run_job } }
    ticket = recurring.tickets.sole
    assert_equal [ "Check backups", "Restore one file", "software", "low" ], [ ticket.title, ticket.description, ticket.category, ticket.priority ]
    assert_equal [ users(:client), users(:agent), users(:agent) ], [ ticket.user, ticket.assignee, ticket.opened_by ]
    assert ticket.due_at
    assert_equal [ [ users(:agent).email ] ], ActionMailer::Base.deliveries.map(&:to)
    assert_equal Date.new(2027, 2, 28), recurring.reload.next_on

    sign_in users(:client)
    get ticket_url(ticket)
    assert_match "repeats monthly", response.body
    assert_no_match "repeating-tickets", response.body
  end

  test "end-of-month dates don't drift" do
    recurring = build
    dates = 3.times.map do
      run_job
      travel_to ZONE.local(*recurring.reload.next_on.then { |d| [ d.year, d.month, d.day ] }, 9)
      recurring.next_on
    end
    assert_equal [ Date.new(2027, 2, 28), Date.new(2027, 3, 31), Date.new(2027, 4, 30) ], dates
  end

  test "each frequency steps correctly" do
    { "weekly" => [ 2, 7 ], "every_2_weeks" => [ 2, 14 ], "quarterly" => [ 4, 30 ] }.each do |frequency, (month, day)|
      assert_equal Date.new(2027, month, day), build(frequency: frequency).next_date_after(Date.new(2027, 1, 31))
    end
    assert_equal Date.new(2028, 1, 31), build(frequency: "yearly").next_date_after(Date.new(2027, 1, 31))
  end

  test "dates missed while the app was down become one ticket" do
    recurring = build(frequency: "weekly")
    travel 40.days
    assert_difference("Ticket.count", 1) { run_job }
    assert_operator recurring.reload.next_on, :>, RecurringTicket.today
  end

  test "waits for the business's morning, not UTC's" do
    recurring = build(next_on: Date.new(2027, 2, 1))
    travel_to ZONE.local(2027, 1, 31, 20, 0) # already Feb 1 in UTC
    assert_no_difference("Ticket.count") { run_job }
    travel_to ZONE.local(2027, 2, 1, 5, 30)
    assert_no_difference("Ticket.count") { run_job }
    travel_to ZONE.local(2027, 2, 1, 6, 5)
    assert_difference("recurring.tickets.count", 1) { run_job }
  end

  test "paused schedules and disabled clients open nothing" do
    build(active: false)
    build
    users(:client).disabled!
    assert_no_difference("Ticket.count") { run_job }
    users(:client).active!
    assert_difference("Ticket.count", 1) { run_job }
  end

  test "one that can't open doesn't stop the others" do
    bad = build
    bad.update_columns(title: "")
    good = build(client: nil)
    run_job
    assert_equal [ 0, 1 ], [ bad.tickets.count, good.tickets.count ]
    assert_equal Date.new(2027, 1, 31), bad.reload.next_on
    assert_equal users(:agent), good.tickets.sole.user
  end

  test "staff set up, change, pause and delete them; tickets stay" do
    sign_in users(:agent)
    post recurring_tickets_url, params: { recurring_ticket: { title: "Patch server", frequency: "weekly", next_on: "2027-01-31", client_id: users(:client).id, category: "" } }
    assert_redirected_to recurring_tickets_url
    recurring = RecurringTicket.last
    assert_equal users(:agent), recurring.created_by
    run_job
    [ recurring_tickets_url, edit_recurring_ticket_url(recurring), client_url(users(:client)), ticket_url(recurring.tickets.sole) ].each do |url|
      get url
      assert_response :success
      assert_match "Patch server", response.body
    end

    patch recurring_ticket_url(recurring), params: { recurring_ticket: { active: "0", next_on: "2027-02-10" } }
    assert_equal [ false, Date.new(2027, 2, 10) ], [ recurring.reload.active?, recurring.anchor_on ]
    assert_no_difference("Ticket.count") { delete recurring_ticket_url(recurring) }
    assert_not RecurringTicket.exists?(recurring.id)
  end

  test "bad input is explained" do
    sign_in users(:agent)
    [ { next_on: "2027-01-30" }, { next_on: "" }, { client_id: users(:admin).id }, { assignee_id: users(:client).id }, { frequency: "hourly" } ].each do |bad|
      assert_no_difference("RecurringTicket.count") do
        post recurring_tickets_url, params: { recurring_ticket: { title: "x", frequency: "weekly", next_on: "2027-02-01" }.merge(bad) }
      end
      assert_response :unprocessable_entity
      assert_select ".alert-danger"
    end
  end

  test "clients can't reach them" do
    sign_in users(:client)
    get recurring_tickets_url
    assert_response :redirect
    assert_no_difference("RecurringTicket.count") do
      post recurring_tickets_url, params: { recurring_ticket: { title: "x", frequency: "weekly", next_on: "2027-02-01" } }
    end
  end
end
