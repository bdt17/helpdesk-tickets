require "test_helper"

# Billing is off unless BILLING_ENABLED=true: the helpdesk is then a free
# ticket portal with no pricing, Billing page or plan limits.
class BillingSwitchTest < ActionDispatch::IntegrationTest
  test "billing is off by default" do
    ENV.delete("BILLING_ENABLED")
    assert_not Plan.billing_enabled?
  ensure
    ENV["BILLING_ENABLED"] = "true"
  end

  test "no pricing on the homepage or in the footer" do
    with_billing_disabled do
      get root_url
      assert_response :success
      assert_select "#plans", count: 0
      assert_not_includes response.body, "Plans &amp; pricing"
    end
  end

  test "the public pages promise no response times and send people to the plans we sell" do
    with_billing_disabled do
      [ root_url, services_url, service_url("network-support"), service_url("managed-it-help-desk") ].each do |url|
        get url
        assert_response :success
        assert_no_match(/Priority plan|hold us to|fully staffed|\b\d+ (hours|days)\b/, response.body)
        assert_select "a[href=?]", "https://network-swap-app.onrender.com/pricing"
      end
    end
  end

  test "clients get no Billing link, and the billing and cancel pages send them to the dashboard" do
    with_billing_disabled do
      sign_in users(:client)
      get dashboard_url
      assert_select "a.nav-link[href=?]", billing_path, count: 0

      get billing_url
      assert_redirected_to dashboard_url
      get billing_cancel_url
      assert_redirected_to dashboard_url
    end
  end

  test "clients are promised no reply time anywhere, but staff still see deadlines" do
    with_billing_disabled do
      times = /\b\d+ (hours|days)\b|Respond by|Overdue|SLA/i
      client = users(:client)
      sign_in client
      get new_ticket_url
      assert_select "select[name='ticket[priority]'] option", text: "Business down - nobody can work"
      assert_no_match(/response within|4-hour/, response.body)

      post tickets_url, params: { ticket: { title: "Server down", description: "Everything", priority: "critical" } }
      assert_match "as soon as we can, most urgent first", flash[:notice]
      assert_no_match times, flash[:notice]
      ticket = Ticket.last
      ticket.update_columns(due_at: 5.hours.ago)
      [ ticket_url(ticket), dashboard_url ].each do |url|
        get url
        assert_response :success
        assert_select "main", text: /Respond by|Overdue/i, count: 0
      end
      assert_select ".stat-tile__label", text: "Waiting on you"

      [ TicketMailer.received(ticket), TicketMailer.logged_for_client(ticket) ].each do |mail|
        [ mail.text_part, mail.html_part ].each do |part|
          assert_match "as soon as we can, most urgent first", CGI.unescapeHTML(part.body.to_s)
          assert_no_match(/respond within/, part.body.to_s)
        end
      end

      sign_in users(:admin)
      [ ticket_url(ticket), dashboard_url ].each do |url|
        get url
        assert_select "main", text: /Overdue/
      end
      assert_match "respond by", TicketMailer.new_ticket(ticket, users(:admin)).text_part.body.to_s
    end
  end

  test "clients can file as many tickets as they need, at any urgency" do
    with_billing_disabled do
      client = users(:client)
      sign_in client
      3.times do |i|
        assert_difference "Ticket.count", 1 do
          post tickets_url, params: { ticket: { title: "Request #{i}", description: "Details", priority: "critical" } }
        end
      end
      assert_equal "critical", Ticket.order(:id).last.priority
      assert_nil client.monthly_ticket_limit
    end
  end

  test "admins don't see the revenue section on reports" do
    with_billing_disabled do
      sign_in users(:admin)
      get reports_index_url
      assert_response :success
      assert_not_includes response.body, "Revenue"
    end
  end
end
