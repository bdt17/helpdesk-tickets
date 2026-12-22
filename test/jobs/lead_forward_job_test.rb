require "test_helper"

class LeadForwardJobTest < ActiveJob::TestCase
  setup do
    ENV["NETWORK_SWAP_API_TOKEN"] = "shared-token"
    @lead = Lead.create!(name: "Dana Buyer", email: "dana@buyer.example", company: "Buyer Co", message: "Need help")
  end

  teardown { ENV.delete("NETWORK_SWAP_API_TOKEN") }

  # Net::HTTP.start's stub returns `response` as the method's result and
  # calls the block with `fake_http` (see ticket_categorizer_test).
  def stub_swap_response(klass, code, body = "{}", &block)
    response = klass.new("1.1", code, "")
    response.define_singleton_method(:body) { body }
    sent = {}
    fake_http = Object.new
    fake_http.define_singleton_method(:request) do |request|
      sent[:path] = request.path
      sent[:auth] = request["Authorization"]
      sent[:body] = JSON.parse(request.body)
      response
    end
    Net::HTTP.stub(:start, ->(*_args, **_opts, &blk) { blk.call(fake_http) }) { block.call(sent) }
  end

  test "a lead is copied to the Network Swap app and its id remembered" do
    stub_swap_response(Net::HTTPCreated, "201", { id: 321 }.to_json) do |sent|
      LeadForwardJob.perform_now(@lead)
      assert_equal "/api/helpdesk/leads", sent[:path]
      assert_equal "Bearer shared-token", sent[:auth]
      assert_equal "dana@buyer.example", sent[:body]["lead"]["email"]
    end
    assert_equal 321, @lead.reload.swap_lead_id
  end

  test "a refused lead (wrong token or bad data) is logged, not retried" do
    stub_swap_response(Net::HTTPUnauthorized, "401") do
      assert_nothing_raised { LeadForwardJob.perform_now(@lead) }
    end
    assert_nil @lead.reload.swap_lead_id
  end

  test "a server error is retried later" do
    stub_swap_response(Net::HTTPInternalServerError, "500") do
      assert_enqueued_with(job: LeadForwardJob) { LeadForwardJob.perform_now(@lead) }
    end
  end

  test "nothing is sent without a token, or twice" do
    Net::HTTP.stub(:start, ->(*) { flunk "should not call the Network Swap app" }) do
      @lead.update_column(:swap_lead_id, 5)
      LeadForwardJob.perform_now(@lead)
      ENV.delete("NETWORK_SWAP_API_TOKEN")
      @lead.update_column(:swap_lead_id, nil)
      LeadForwardJob.perform_now(@lead)
    end
    assert_nil @lead.reload.swap_lead_id
  end
end
