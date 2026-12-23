require "test_helper"

class NetworkSwapLinkTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper
  include ActiveSupport::Testing::TimeHelpers

  setup { Rails.cache.clear }

  test "new contact-form leads are queued for the Network Swap app only when the token is set" do
    form_token = travel_to(1.minute.ago) { LeadSpamCheck.form_token }
    params = { form_token: form_token, lead: { name: "Sam", email: "sam@buyer.example", company: "Co", message: "Hi" } }
    assert_no_enqueued_jobs(only: LeadForwardJob) { post leads_url, params: params }

    ENV["NETWORK_SWAP_API_TOKEN"] = "shared-token"
    assert_enqueued_jobs(1, only: LeadForwardJob) { post leads_url, params: params }
  ensure
    ENV.delete("NETWORK_SWAP_API_TOKEN")
  end

  test "staff get a Quote this button that opens a prefilled quote in the Network Swap app" do
    ticket = tickets(:one)
    sign_in users(:agent)
    get ticket_url(ticket)
    link = css_select("a[href^='https://network-swap-app.onrender.com/quotes/new?']").first
    assert link, "Quote this link missing"
    query = Rack::Utils.parse_query(URI(link["href"]).query)
    assert_equal ticket.title, query["title"]
    assert_equal "From helpdesk ticket ##{ticket.id}: #{ticket_url(ticket)}", query["scope"]
    sign_out :user

    sign_in users(:employee)
    get ticket_url(ticket)
    assert_select "a[href*='/quotes/new']", count: 0
  end
end
