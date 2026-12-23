require "test_helper"

class LeadsControllerTest < ActionDispatch::IntegrationTest
  include ActionMailer::TestHelper
  include ActiveJob::TestHelper
  include ActiveSupport::Testing::TimeHelpers

  setup { Rails.cache.clear }

  # A form shown `seconds` ago.
  def form_token(seconds = 60) = travel_to(seconds.seconds.ago) { LeadSpamCheck.form_token }

  def lead_params(overrides = {})
    { form_token: form_token, lead: { name: "Sam Buyer", email: "sam@buyer.example", company: "Buyer Co", message: "Need help" }.merge(overrides) }
  end

  test "the homepage has the contact form" do
    get root_url
    assert_select "form[action=?]", leads_path
  end

  test "anyone can submit the contact form; it's saved and admins are emailed" do
    assert_difference "Lead.count", 1 do
      assert_enqueued_emails User.admin.count do
        post leads_url, params: lead_params
      end
    end
    assert_redirected_to root_url
    assert_match(/Thanks/, flash[:notice])
  end

  test "an invalid submission saves nothing and explains why" do
    assert_no_difference "Lead.count" do
      post leads_url, params: lead_params(email: "nope")
    end
    assert_match(/Email/, flash[:alert])
  end

  test "status can't be set from the public form" do
    post leads_url, params: lead_params(status: "won")
    assert_equal "new", Lead.order(:created_at).last.status
  end

  test "honeypot submissions look successful but save nothing" do
    assert_no_difference "Lead.count" do
      post leads_url, params: lead_params.merge(website: "http://spam.example")
    end
    assert_match(/Thanks/, flash[:notice])
  end

  test "suspected spam looks sent, but is held without an email or forwarding" do
    ENV["NETWORK_SWAP_API_TOKEN"] = "shared-token"
    spam = [
      lead_params(company: "google", message: "Hola, quería saber tu precio.."),
      lead_params(message: "READ THE NEWS AND DRIVE RESULTS WORTH $50,000,000 PER MONTH https://gokub.link/x"),
      lead_params(message: "Read https://telegra.ph/Read-the-latest-news"),
      lead_params.merge(form_token: form_token(1)),
      lead_params.except(:form_token)
    ]
    spam.each do |params|
      assert_no_enqueued_jobs { post leads_url, params: params }
      assert_match(/Thanks/, flash[:notice])
      assert_equal "spam", Lead.order(:id).last.status
    end
  ensure
    ENV.delete("NETWORK_SWAP_API_TOKEN")
  end

  test "ordinary messages that brush against the spam rules still get through" do
    [ { company: "Google Fiber installers" }, { message: "Our budget is $1,500 per month. See https://buyer.example" },
      { message: "We're a $2,000,000 company and need IT help" }, { message: "" } ].each do |overrides|
      post leads_url, params: lead_params(overrides)
      assert_equal "new", Lead.order(:id).last.status, overrides.inspect
    end
  end

  test "the homepage form carries a token that passes once a person has had time to type" do
    get root_url
    token = css_select("input[name=form_token]").first["value"]
    params = lead_params.merge(form_token: token)
    travel(10.seconds) { post leads_url, params: params }
    assert_equal "new", Lead.order(:id).last.status
  end

  test "staff can move leads to spam in bulk; they leave the All tab and can be rescued" do
    sign_in users(:admin)
    patch bulk_update_leads_url, params: { lead_ids: [ leads(:new_lead).id ], status: "spam" }
    assert_redirected_to leads_url
    get leads_url
    assert_no_match "Pat Prospect", response.body
    get leads_url(status: "spam")
    assert_match "Pat Prospect", response.body
    assert_select "form#bulk-form[data-controller=bulk-select]"
    assert_select "input.bulk-all[form=bulk-form]"
    assert_select "input.bulk-row[form=bulk-form][value=?]", leads(:new_lead).id.to_s

    ENV["NETWORK_SWAP_API_TOKEN"] = "shared-token"
    assert_enqueued_with(job: LeadForwardJob, args: [ leads(:new_lead) ]) do
      patch bulk_update_leads_url, params: { lead_ids: [ leads(:new_lead).id ], status: "new", return_status: "spam" }
    end
    assert_equal "new", leads(:new_lead).reload.status
  ensure
    ENV.delete("NETWORK_SWAP_API_TOKEN")
  end

  test "clients can't bulk update leads" do
    sign_in users(:client)
    patch bulk_update_leads_url, params: { lead_ids: [ leads(:new_lead).id ], status: "spam" }
    assert_equal "new", leads(:new_lead).reload.status
  end

  test "submissions are rate-limited per IP" do
    5.times { |n| post leads_url, params: lead_params(email: "s#{n}@buyer.example") }
    assert_no_difference "Lead.count" do
      post leads_url, params: lead_params(email: "blocked@buyer.example")
    end
    assert_match(/Too many/, flash[:alert])
  end

  test "staff can list and filter leads" do
    sign_in users(:agent)
    get leads_url
    assert_response :success
    assert_match "Pat Prospect", response.body
    get leads_url(status: "won")
    assert_match "Wendy Won", response.body
    assert_no_match "Pat Prospect", response.body
  end

  test "staff can update a lead's status" do
    sign_in users(:admin)
    patch lead_url(leads(:new_lead)), params: { lead: { status: "contacted" } }
    assert_equal "contacted", leads(:new_lead).reload.status
  end

  test "clients and employees can't see or change leads" do
    %i[client employee].each do |role|
      sign_in users(role)
      get leads_url
      assert_redirected_to root_url
      patch lead_url(leads(:new_lead)), params: { lead: { status: "lost" } }
      assert_equal "new", leads(:new_lead).reload.status
      sign_out :user
    end
  end

  test "signed-out visitors can't see leads" do
    get leads_url
    assert_redirected_to new_user_session_url
  end
end
