require "test_helper"

class WeeklySummaryJobTest < ActiveJob::TestCase
  include ActionMailer::TestHelper

  # Billing off, like production (no client ticket cap).
  setup do
    ActionMailer::Base.deliveries.clear
    ENV["BILLING_ENABLED"] = "false"
  end
  teardown { ENV["BILLING_ENABLED"] = "true" }

  test "every active admin gets the weekly summary, nobody else" do
    users(:agent) # staff but not admin
    perform_enqueued_jobs { WeeklySummaryJob.perform_now }
    assert_equal [ [ users(:admin).email ] ], ActionMailer::Base.deliveries.map(&:to)
    assert_match "Your week at Thomas IT", ActionMailer::Base.deliveries.last.subject
  end

  test "disabled admins are skipped" do
    users(:admin).update!(status: :disabled)
    assert_no_enqueued_emails { WeeklySummaryJob.perform_now }
  end

  test "the summary counts last week's tickets by type, quote requests, leads and billable time" do
    client = users(:client)
    ticket = Ticket.create!(user: client, title: "New laptop for Sam", description: "x", category: "order", quote_requested_at: 1.day.ago)
    Ticket.create!(user: client, title: "Invoice question", description: "x", category: "billing")
    Ticket.create!(user: client, title: "Old one", description: "x", category: "billing", created_at: 10.days.ago)
    Lead.create!(name: "Dana Buyer", email: "dana@buyer.example", company: "Buyer Co")
    ticket.time_entries.create!(user: users(:agent), minutes: 90, worked_on: Date.current, billable: true)

    stats = WeeklySummary.new.stats
    assert_includes stats[:new_by_type], [ "Order / new equipment", 1 ]
    assert_includes stats[:new_by_type], [ "Billing question", 1 ]
    assert_equal [ ticket ], stats[:quote_requests]
    assert_equal Lead.where(created_at: 7.days.ago..).count, stats[:lead_count]
    assert_includes stats[:leads].map(&:name), "Dana Buyer"
    assert_equal 90, stats[:billable_minutes_week]

    mail = AdminSummaryMailer.weekly(users(:admin), stats)
    [ mail.html_part.body.to_s, mail.text_part.body.to_s ].each do |body|
      assert_match "New laptop for Sam", body
      assert_match "Dana Buyer", body
      assert_match "1h 30m", body
    end
  end
end
