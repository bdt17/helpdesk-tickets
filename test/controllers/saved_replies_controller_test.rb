require "test_helper"

class SavedRepliesControllerTest < ActionDispatch::IntegrationTest
  setup do
    @reply = SavedReply.create!(title: "Password reset", body: "Go to /users/password/new and enter your email.")
  end

  test "staff can list, add, edit and delete saved replies" do
    sign_in users(:agent)

    get saved_replies_url
    assert_response :success
    assert_includes response.body, "Password reset"

    assert_difference "SavedReply.count", 1 do
      post saved_replies_url, params: { saved_reply: { title: "VPN setup", body: "Install the client, then sign in." } }
    end
    assert_redirected_to saved_replies_url

    patch saved_reply_url(@reply), params: { saved_reply: { title: "Password reset (updated)" } }
    assert_equal "Password reset (updated)", @reply.reload.title

    assert_difference "SavedReply.count", -1 do
      delete saved_reply_url(@reply)
    end
  end

  test "a blank saved reply is rejected" do
    sign_in users(:agent)
    assert_no_difference "SavedReply.count" do
      post saved_replies_url, params: { saved_reply: { title: "", body: "" } }
    end
    assert_response :unprocessable_entity
  end

  test "clients and employees can't see or change saved replies" do
    %i[client employee].each do |role|
      sign_in users(role)
      get saved_replies_url
      assert_redirected_to root_url
      assert_no_difference "SavedReply.count" do
        post saved_replies_url, params: { saved_reply: { title: "x", body: "y" } }
      end
      sign_out :user
    end
  end

  test "the ticket page offers saved replies to staff only" do
    ticket = tickets(:one)

    sign_in users(:agent)
    get ticket_url(ticket)
    assert_select "select[aria-label='Insert a saved reply'] option", text: "Password reset"
    replies = JSON.parse(css_select("form[data-saved-reply-replies-value]").first["data-saved-reply-replies-value"])
    assert_equal @reply.body, replies[@reply.id.to_s]
    sign_out :user

    sign_in users(:employee)
    get ticket_url(ticket)
    assert_select "select[aria-label='Insert a saved reply']", count: 0
    assert_not_includes response.body, "Go to /users/password/new"
  end
end
