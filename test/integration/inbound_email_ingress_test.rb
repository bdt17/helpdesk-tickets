require "test_helper"

# The endpoint Postmark posts to once ACTION_MAILBOX_INGRESS=postmark.
class InboundEmailIngressTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    ENV["BILLING_ENABLED"] = "false"
    @ingress, ActionMailbox.ingress = ActionMailbox.ingress, :postmark
    @password, ENV["RAILS_INBOUND_EMAIL_PASSWORD"] = ENV["RAILS_INBOUND_EMAIL_PASSWORD"], "test-ingress-pw"
  end

  teardown do
    ENV["BILLING_ENABLED"] = "true"
    ActionMailbox.ingress = @ingress
    @password ? ENV["RAILS_INBOUND_EMAIL_PASSWORD"] = @password : ENV.delete("RAILS_INBOUND_EMAIL_PASSWORD")
  end

  def raw = Mail.new(from: users(:client).email, to: "support@thomasinformationtechnology.com", subject: "Laptop fan loud", body: "Very loud").to_s
  def auth(pw) = { "Authorization" => ActionController::HttpAuthentication::Basic.encode_credentials("actionmailbox", pw) }

  test "Postmark's post with the password becomes a ticket" do
    assert_difference -> { users(:client).tickets.count }, 1 do
      perform_enqueued_jobs do
        post "/rails/action_mailbox/postmark/inbound_emails", params: { RawEmail: raw }, headers: auth("test-ingress-pw")
      end
    end
    assert_response :no_content
  end

  test "a wrong password is refused" do
    post "/rails/action_mailbox/postmark/inbound_emails", params: { RawEmail: raw }, headers: auth("guess")
    assert_response :unauthorized
  end
end
