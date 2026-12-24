require "test_helper"

class ResendInboundTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  KEY = "0123456789abcdef0123456789abcdef"
  ENV_KEYS = %w[ACTION_MAILBOX_INGRESS RESEND_WEBHOOK_SECRET RESEND_INBOUND_API_KEY].freeze

  setup do
    ENV["BILLING_ENABLED"] = "false"
    ENV["ACTION_MAILBOX_INGRESS"] = "resend"
    ENV["RESEND_WEBHOOK_SECRET"] = "whsec_#{Base64.strict_encode64(KEY)}"
    ENV["RESEND_INBOUND_API_KEY"] = "test-key"
  end

  teardown do
    ENV["BILLING_ENABLED"] = "true"
    ENV_KEYS.each { |key| ENV.delete(key) }
  end

  def deliver(body: { type: "email.received", data: { email_id: "em_1" } }.to_json, signed_body: body, at: Time.current)
    timestamp = at.to_i.to_s
    signature = Base64.strict_encode64(OpenSSL::HMAC.digest("SHA256", KEY, "msg_1.#{timestamp}.#{signed_body}"))
    post "/webhooks/resend", params: body, headers: {
      "Content-Type" => "application/json", "svix-id" => "msg_1", "svix-timestamp" => timestamp,
      "svix-signature" => "v1,b2xk v1,#{signature}"
    }
  end

  # Answers each request by host, recording host and Authorization header.
  def stub_resend(replies)
    requests = []
    start = lambda do |host, *_args, **_opts, &block|
      http = Object.new
      http.define_singleton_method(:request) do |request|
        requests << [ host, request.path, request["Authorization"] ]
        klass, body = replies.fetch(host)
        klass.new("1.1", klass == Net::HTTPOK ? "200" : "500", "").tap { |r| r.define_singleton_method(:body) { body } }
      end
      block.call(http)
    end
    Net::HTTP.stub(:start, start) { yield requests }
  end

  test "a signed webhook downloads the email and opens one ticket, even if repeated" do
    raw = Mail.new(from: users(:client).email, to: "support@thomasinformationtechnology.com", subject: "Laptop fan loud",
                   body: "Very loud", message_id: "<abc@client.example>").to_s
    details = { raw: { download_url: "https://files.example/raw?sig=1" } }.to_json

    stub_resend("api.resend.com" => [ Net::HTTPOK, details ], "files.example" => [ Net::HTTPOK, raw ]) do |requests|
      assert_difference -> { users(:client).tickets.count }, 1 do
        perform_enqueued_jobs { 2.times { deliver } }
      end
      assert_response :ok
      assert_equal [ "api.resend.com", "/emails/receiving/em_1", "Bearer test-key" ], requests.first
      assert_equal [ "files.example", "/raw?sig=1", nil ], requests.second
    end
    assert_equal "Laptop fan loud", users(:client).tickets.order(:id).last.title
  end

  test "a tampered, stale or unsigned webhook is refused" do
    assert_no_enqueued_jobs do
      deliver(signed_body: "{}")
      assert_response :unauthorized
      deliver(at: 10.minutes.ago)
      assert_response :unauthorized
      post "/webhooks/resend", params: "{}", headers: { "Content-Type" => "application/json" }
      assert_response :unauthorized
      ENV.delete("RESEND_WEBHOOK_SECRET")
      deliver
      assert_response :unauthorized
    end
  end

  test "it's off unless Resend is the chosen provider, and other events are ignored" do
    assert_no_enqueued_jobs do
      deliver(body: { type: "email.sent", data: { email_id: "em_1" } }.to_json)
      assert_response :ok
      ENV["ACTION_MAILBOX_INGRESS"] = "postmark"
      deliver
      assert_response :not_found
    end
  end

  test "an email that can't be saved yet is retried, not lost" do
    details = { raw: { download_url: "https://files.example/raw" } }.to_json
    stub_resend("api.resend.com" => [ Net::HTTPOK, details ], "files.example" => [ Net::HTTPOK, "Subject: x\r\n\r\ny" ]) do
      ActiveStorage::Blob.service.stub(:upload, ->(*, **) { raise Errno::EACCES }) do
        assert_enqueued_with(job: ResendInboundJob) { ResendInboundJob.perform_now("em_1") }
      end
    end
  end

  test "a Resend outage is retried" do
    stub_resend("api.resend.com" => [ Net::HTTPInternalServerError, "" ]) do
      assert_enqueued_with(job: ResendInboundJob) { ResendInboundJob.perform_now("em_1") }
    end
  end
end
