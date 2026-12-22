require "test_helper"

class BusinessHoursTest < ActiveSupport::TestCase
  include ActiveSupport::Testing::TimeHelpers

  teardown { %w[BUSINESS_HOURS BUSINESS_TIME_ZONE EMERGENCY_PHONE].each { |k| ENV.delete(k) } }

  def az(*args) = ActiveSupport::TimeZone["Arizona"].local(*args)

  test "default is Mon-Fri 8am-5pm Arizona" do
    assert BusinessHours.open?(az(2026, 12, 21, 9, 0))       # Monday 9am
    assert_not BusinessHours.open?(az(2026, 12, 21, 17, 0))  # Monday 5pm
    assert_not BusinessHours.open?(az(2026, 12, 20, 10, 0))  # Sunday
    assert_equal "Mon–Fri, 8:00am–5:00pm (Arizona time)", BusinessHours.description
  end

  test "next opening, in words" do
    assert_equal "8:00am tomorrow", BusinessHours.next_opening_phrase(az(2026, 12, 21, 18, 0))
    assert_equal "8:00am Monday", BusinessHours.next_opening_phrase(az(2026, 12, 19, 12, 0)) # Saturday
    assert_equal "8:00am today", BusinessHours.next_opening_phrase(az(2026, 12, 22, 6, 0))
  end

  test "hours and zone come from the environment; a bad value falls back to the default" do
    ENV["BUSINESS_HOURS"] = "mon-sat 07:30-18:00"
    ENV["BUSINESS_TIME_ZONE"] = "Eastern Time (US & Canada)"
    eastern = ActiveSupport::TimeZone["Eastern Time (US & Canada)"]
    assert BusinessHours.open?(eastern.local(2026, 12, 19, 7, 45)) # Saturday
    ENV["BUSINESS_HOURS"] = "whenever"
    assert_not BusinessHours.open?(eastern.local(2026, 12, 19, 9, 0))
  end
end
