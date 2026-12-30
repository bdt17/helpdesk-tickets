require "test_helper"

class SessionsControllerTest < ActionDispatch::IntegrationTest
  setup { Rails.cache.clear }

  test "a correct password signs in" do
    post user_session_url, params: { user: { email: users(:client).email, password: "password1234" } }
    assert_response :see_other
    get dashboard_url
    assert_response :success
  end

  test "sign-in is rate-limited per IP across different accounts" do
    # Spread over several accounts so lockable (per-account, 5 failures)
    # never kicks in - this is the credential-stuffing case it can't stop.
    emails = %i[employee other_employee agent admin client].map { |name| users(name).email }
    10.times do |n|
      post user_session_url, params: { user: { email: emails[n % emails.size], password: "wrong-password" } }
    end

    post user_session_url, params: { user: { email: users(:client).email, password: "password1234" } }

    assert_redirected_to new_user_session_url
    assert_equal "Too many sign-in attempts. Please try again in a few minutes.", flash[:alert]
    get dashboard_url
    assert_redirected_to new_user_session_url
  end

  # Requests reach the app as: visitor -> Cloudflare -> Render -> app.
  test "sign-in is limited per visitor, whichever Cloudflare server they come through" do
    10.times { |n| sign_in_from("203.0.113.7, 104.22.72.#{n + 1}, 10.1.2.3") }

    sign_in_from("203.0.113.7, 162.158.186.193, 10.1.2.3")
    assert_match "Too many sign-in attempts", flash[:alert]

    sign_in_from("203.0.113.8, 104.22.72.1, 10.1.2.3")
    assert_no_match(/Too many/, flash[:alert].to_s)
  end

  test "making up a new address each time doesn't get around the sign-in limit" do
    10.times { |n| sign_in_from("198.51.100.#{n + 1}, 203.0.113.7, 104.22.72.73") }

    sign_in_from("198.51.100.99, 203.0.113.7, 104.22.72.73")
    assert_match "Too many sign-in attempts", flash[:alert]
  end

  private

  def sign_in_from(forwarded)
    post user_session_url, params: { user: { email: "nobody@example.com", password: "wrong-password" } },
         headers: { "X-Forwarded-For" => forwarded }
  end
end
