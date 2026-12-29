require "test_helper"

class SiteHostsTest < ActiveSupport::TestCase
  test "both of our addresses work whichever one the settings name" do
    [ nil, "thomasinformationtechnology.com", "support.thomasinformationtechnology.com" ].each do |app_host|
      hosts = SiteHosts.all({ "APP_HOST" => app_host, "RENDER_EXTERNAL_HOSTNAME" => "helpdesk.onrender.com" }.compact)
      assert_includes hosts, "thomasinformationtechnology.com"
      assert_includes hosts, "www.thomasinformationtechnology.com"
      assert_includes hosts, "support.thomasinformationtechnology.com"
      assert_includes hosts, "helpdesk.onrender.com"
    end
  end

  test "other addresses are refused unless they're set" do
    assert_not_includes SiteHosts.all({}), "evil.example"
    hosts = SiteHosts.all("APP_HOST" => "help.example.com", "ALLOWED_HOSTS" => "a.example, b.example")
    assert_empty %w[help.example.com www.help.example.com a.example b.example] - hosts
    assert_not_includes hosts, ""
  end
end
