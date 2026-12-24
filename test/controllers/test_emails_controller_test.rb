require "test_helper"

class TestEmailsControllerTest < ActionDispatch::IntegrationTest
  include ActionMailer::TestHelper

  setup { Rails.cache.clear }

  test "an admin can email themselves a test from System health" do
    sign_in users(:admin)
    get reports_index_url
    assert_select "form[action=?]", test_email_path

    assert_emails(1) { post test_email_url }
    assert_equal [ users(:admin).email ], ActionMailer::Base.deliveries.last.to
    assert_match "Test sent to #{users(:admin).email}", flash[:notice]
  end

  test "a refusal from the provider is shown, not a crash" do
    sign_in users(:admin)
    refused = Object.new
    refused.define_singleton_method(:deliver_now) { raise Net::SMTPAuthenticationError, "535 Invalid key" }
    SystemMailer.stub(:test_message, refused) { post test_email_url }
    assert_redirected_to reports_index_url
    assert_match "535 Invalid key", flash[:alert]
  end

  test "agents and clients can't send one" do
    %i[agent client].each do |role|
      sign_in users(role)
      assert_no_emails { post test_email_url }
      assert_redirected_to root_url
      sign_out :user
    end
  end
end
