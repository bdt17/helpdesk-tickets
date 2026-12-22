require "test_helper"

# Billable time, the upsell list, replacement-quote requests and the
# Google review ask. Runs with billing off, like production.
class MoneyFeaturesTest < ActionDispatch::IntegrationTest
  teardown { ENV["BILLING_ENABLED"] = "true" }

  setup do
    ENV["BILLING_ENABLED"] = "false"
    @client = users(:client)
    @ticket = Ticket.create!(user: @client, title: "Router keeps dropping", description: "x", category: "network", swap_ticket_number: "55")
  end

  test "staff log time as billable or not" do
    sign_in users(:agent)
    post ticket_time_entries_url(@ticket), params: { time_entry: { minutes: 45, note: "Reset router", billable: "1" } }
    post ticket_time_entries_url(@ticket), params: { time_entry: { minutes: 10, note: "Internal check", billable: "0" } }
    assert_equal [ true, false ], @ticket.time_entries.order(:id).pluck(:billable)

    get ticket_url(@ticket)
    assert_select "input[type=checkbox][name='time_entry[billable]'][checked]"
  end

  test "the billable time report totals billable time per client and exports CSV" do
    @ticket.time_entries.create!(user: users(:agent), minutes: 90, worked_on: Date.current, billable: true, note: "=SUM(A1)")
    @ticket.time_entries.create!(user: users(:agent), minutes: 30, worked_on: Date.current, billable: false)

    sign_in users(:admin)
    ENV["BILLABLE_HOURLY_RATE"] = "100"
    get billable_time_url
    assert_response :success
    assert_select ".billable-client h2", text: @client.email
    assert_includes response.body, "1h 30m"
    assert_includes response.body, "$150.00"

    get billable_time_url(format: :csv)
    assert_equal "text/csv", response.media_type
    rows = CSV.parse(response.body)
    assert_equal 2, rows.size
    assert_equal [ @client.email, "##{@ticket.id}", "#55", "90", "150.00", "'=SUM(A1)" ], rows[1].values_at(0, 2, 3, 6, 8, 9)
  ensure
    ENV.delete("BILLABLE_HOURLY_RATE")
  end

  test "only admins see the billable time report" do
    sign_in users(:agent)
    get billable_time_url
    assert_redirected_to root_url
  end

  test "busy clients show up in the upsell list" do
    2.times { |i| Ticket.create!(user: @client, title: "More #{i}", description: "x") }
    sign_in users(:admin)
    get reports_index_url
    assert_select "#upsell .upsell-row td", text: @client.email
  end

  test "with billing off, admins still get System health, minus the Stripe checks" do
    sign_in users(:admin)
    get reports_index_url
    assert_select "li.health-check", minimum: 1
    assert_not_includes response.body, "Stripe webhook secret"
    assert_select "#upsell"
  end

  test "a client can ask for a replacement quote on a network ticket, and staff mark it sent" do
    sign_in @client
    get ticket_url(@ticket)
    assert_select ".quote-offer"

    assert_difference "@ticket.comments.count", 1 do
      post ticket_quote_request_url(@ticket)
    end
    assert @ticket.reload.quote_requested?
    sign_out :user

    sign_in users(:agent)
    get tickets_url
    assert_includes response.body, "Quote requested"
    delete ticket_quote_request_url(@ticket)
    assert_not @ticket.reload.quote_requested?
    assert @ticket.comments.order(:id).last.internal?
    sign_out :user

    sign_in @client
    get ticket_url(@ticket)
    assert_select ".quote-offer", count: 0
  end

  test "no quote offer on software tickets, and other clients can't request one" do
    software = Ticket.create!(user: @client, title: "Excel crash", description: "x", category: "software")
    sign_in @client
    get ticket_url(software)
    assert_select ".quote-offer", count: 0
    post ticket_quote_request_url(software)
    assert_nil software.reload.quote_requested_at
    sign_out :user

    sign_in users(:employee)
    post ticket_quote_request_url(@ticket)
    assert_nil @ticket.reload.quote_requested_at
  end

  test "a 5-star rating asks for a Google review when GOOGLE_REVIEW_URL is set" do
    ENV["GOOGLE_REVIEW_URL"] = "https://g.page/r/example/review"
    @ticket.update!(status: :resolved, satisfaction_rating: 5)
    four = Ticket.create!(user: @client, title: "Other", description: "x", status: :resolved, satisfaction_rating: 4)

    sign_in @client
    get ticket_url(@ticket)
    assert_select ".review-ask a[href=?]", "https://g.page/r/example/review"
    get ticket_url(four)
    assert_select ".review-ask", count: 0
  ensure
    ENV.delete("GOOGLE_REVIEW_URL")
  end
end
