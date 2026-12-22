require "test_helper"

class AfterHoursAndNudgeTest < ActionDispatch::IntegrationTest
  include ActiveSupport::Testing::TimeHelpers
  include ActiveJob::TestHelper
  include ActionMailer::TestHelper

  SUNDAY = ActiveSupport::TimeZone["Arizona"].local(2026, 12, 20, 10, 0)
  MONDAY = ActiveSupport::TimeZone["Arizona"].local(2026, 12, 21, 10, 0)

  setup do
    ENV["BILLING_ENABLED"] = "false"
    ENV["EMERGENCY_PHONE"] = "(602) 555-0100"
    ActionMailer::Base.deliveries.clear
  end

  teardown do
    ENV["BILLING_ENABLED"] = "true"
    ENV.delete("EMERGENCY_PHONE")
  end

  test "clients see the after-hours notice when closed, not when open; staff never do" do
    travel_to SUNDAY do
      sign_in users(:client)
      get new_ticket_url
      assert_select ".after-hours-notice", text: /8:00am tomorrow/
      assert_select ".after-hours-notice a[href='tel:6025550100']"
      sign_out :user

      sign_in users(:agent)
      get new_ticket_url
      assert_select ".after-hours-notice", count: 0
    end

    travel_to MONDAY do
      sign_in users(:client)
      get new_ticket_url
      assert_select ".after-hours-notice", count: 0
    end
  end

  test "the confirmation email and notice mention when we open" do
    travel_to SUNDAY do
      sign_in users(:client)
      perform_enqueued_jobs do
        post tickets_url, params: { ticket: { title: "Printer down", description: "x" } }
      end
      assert_match "8:00am tomorrow", flash[:notice]
      received = ActionMailer::Base.deliveries.find { |m| m.subject.start_with?("We received") }
      assert_match "We're closed right now", received.text_part.body.to_s
      assert_match "(602) 555-0100", received.html_part.body.to_s
    end
  end

  test "a client reply waits for staff; a public staff reply answers it, an internal note doesn't" do
    ticket = Ticket.create!(user: users(:client), title: "VPN", description: "x")
    ticket.comments.create!(user: users(:client), body: "Still broken")
    assert ticket.reload.awaiting_reply_since

    ticket.comments.create!(user: users(:agent), body: "Looking", internal: true)
    assert ticket.reload.awaiting_reply_since

    ticket.comments.create!(user: users(:agent), body: "Fixed it - try now")
    assert_nil ticket.reload.awaiting_reply_since
  end

  test "the assignee is nudged once, after 4 hours, during business hours" do
    ticket = Ticket.create!(user: users(:client), title: "VPN", description: "x", assignee: users(:agent))
    travel_to(MONDAY - 5.hours) { ticket.comments.create!(user: users(:client), body: "Any update?") } # 5am Monday

    travel_to(MONDAY - 4.hours - 30.minutes) do # 5:30am: closed
      assert_no_enqueued_emails { UnansweredReplyNudgeJob.perform_now }
    end
    travel_to MONDAY do
      assert_enqueued_email_with TicketMailer, :reply_waiting, args: [ ticket, users(:agent) ] do
        UnansweredReplyNudgeJob.perform_now
      end
      assert_no_enqueued_emails { UnansweredReplyNudgeJob.perform_now }
    end
  end

  test "staff can bulk-assign and resolve tickets from the list" do
    a = Ticket.create!(user: users(:client), title: "A", description: "x")
    b = Ticket.create!(user: users(:client), title: "B", description: "x")
    sign_in users(:admin)
    get tickets_url
    assert_select "form#bulk-form"
    assert_select "input.bulk-row[form=bulk-form][value=?]", a.id.to_s

    assert_enqueued_emails 4 do # per ticket: "resolved" to the client + "assigned" to the agent
      patch bulk_update_tickets_url, params: { ticket_ids: [ a.id, b.id ], status: "resolved", assignee_id: users(:agent).id }
    end
    assert_equal [ "resolved", "resolved" ], [ a.reload.status, b.reload.status ]
    assert_equal [ users(:agent).id ] * 2, [ a.assignee_id, b.assignee_id ]
    assert_match "Updated 2 tickets", flash[:notice]

    patch bulk_update_tickets_url, params: { ticket_ids: [ a.id ], assignee_id: "none" }
    assert_nil a.reload.assignee_id
  end

  test "clients get no bulk bar and can't bulk update" do
    mine = Ticket.create!(user: users(:client), title: "Mine", description: "x")
    sign_in users(:client)
    get tickets_url
    assert_select "form#bulk-form", count: 0
    patch bulk_update_tickets_url, params: { ticket_ids: [ mine.id ], status: "closed" }
    assert_equal "open", mine.reload.status
  end
end
