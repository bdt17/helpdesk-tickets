require "test_helper"

class AnnouncementsControllerTest < ActionDispatch::IntegrationTest
  test "staff post an announcement and every signed-in user sees the banner" do
    sign_in users(:agent)
    assert_difference "Announcement.count", 1 do
      post announcements_url, params: { announcement: { message: "Microsoft 365 is down", level: "danger", duration: "8h" } }
    end
    announcement = Announcement.last
    assert_equal users(:agent), announcement.created_by
    assert_in_delta 8.hours.from_now, announcement.expires_at, 5.seconds
    sign_out :user

    sign_in users(:client)
    get dashboard_url
    assert_select ".announcement-bar--danger", text: /Microsoft 365 is down/
  end

  test "an ended or expired announcement no longer shows" do
    ended = Announcement.create!(message: "Old outage", level: "warning", active: false)
    expired = Announcement.create!(message: "Expired notice", level: "info", expires_at: 1.minute.ago)

    sign_in users(:client)
    get dashboard_url
    assert_not_includes response.body, ended.message
    assert_not_includes response.body, expired.message
  end

  test "End now stops the banner" do
    announcement = Announcement.create!(message: "Maintenance tonight", level: "info")
    sign_in users(:admin)
    patch announcement_url(announcement)
    assert_not announcement.reload.current?
  end

  test "announcements aren't shown to signed-out visitors" do
    Announcement.create!(message: "Internal outage note", level: "warning")
    get root_url
    assert_not_includes response.body, "Internal outage note"
  end

  test "clients can't post announcements" do
    sign_in users(:client)
    assert_no_difference "Announcement.count" do
      post announcements_url, params: { announcement: { message: "Hi", level: "info" } }
    end
    assert_redirected_to root_url
  end

  test "an unknown level is rejected" do
    sign_in users(:agent)
    assert_no_difference "Announcement.count" do
      post announcements_url, params: { announcement: { message: "Hi", level: "party" } }
    end
    assert_response :unprocessable_entity
  end
end
