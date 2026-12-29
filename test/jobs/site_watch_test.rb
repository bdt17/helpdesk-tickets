require "test_helper"
require "socket"

class SiteWatchTest < ActiveJob::TestCase
  include ActionMailer::TestHelper

  DOWN = [ SiteWatch::DOWN, "It answered with code 502." ].freeze
  FINE = [ nil, nil ].freeze

  # Answers one request with exactly this, like a real server.
  def probe(code, body)
    server = TCPServer.new("127.0.0.1", 0)
    thread = Thread.new do
      client = server.accept
      nil until client.gets.to_s.strip.empty?
      client.write "HTTP/1.1 #{code} X\r\nContent-Length: #{body.bytesize}\r\nConnection: close\r\n\r\n#{body}"
      client.close
    end
    SiteWatch.probe("http://127.0.0.1:#{server.addr[1]}/status")
  ensure
    thread&.kill
    server&.close
  end

  def check(result)
    SiteWatch.stub(:probe, result) { perform_enqueued_jobs { SiteWatchJob.perform_now } }
  end

  setup { ActionMailer::Base.deliveries.clear }

  def subjects = ActionMailer::Base.deliveries.map(&:subject).uniq

  test "reads the other app's status page" do
    assert_equal FINE, probe(200, '{"database":true,"backups":"off"}')
    assert_equal [ "has a problem: background jobs have stopped and the database isn't working", nil ], probe(503, '{"database":false,"background_jobs":false,"backups":"off"}')
    assert_equal [ "has a problem: a background job failed", nil ], probe(503, '{"no_failed_jobs":false}')
    assert_equal [ "has a problem: something new", nil ], probe(503, '{"something_new":false}')
    assert_equal DOWN, probe(502, "<html>Bad gateway</html>")
    assert_equal [ SiteWatch::DOWN, "It answered with code 200." ], probe(200, "<html>Parked</html>")
    assert_equal SiteWatch::DOWN, SiteWatch.probe("http://127.0.0.1:1/status").first
  end

  test "one blip is quiet, two in a row email once, and again when it's back" do
    check(DOWN)
    check(FINE)
    check(DOWN)
    assert_empty subjects

    check(DOWN)
    assert_equal [ "#{SiteWatch::NAME} isn't answering" ], subjects
    assert_match "code 502", ActionMailer::Base.deliveries.last.text_part.body.to_s
    assert_no_emails { 3.times { check(DOWN) } }

    travel 30.minutes
    check(FINE)
    assert_equal "#{SiteWatch::NAME} is working again", subjects.last
    assert_match "about 30 minutes", ActionMailer::Base.deliveries.last.text_part.body.to_s
    assert_no_emails { check(FINE) }
  end

  test "a different problem is reported once it's been seen twice" do
    2.times { check(DOWN) }
    slow = [ "has a problem: database", nil ]
    assert_no_emails { check(slow) }
    check(slow)
    assert_equal "#{SiteWatch::NAME} has a problem: database", subjects.last
  end

  test "an old result doesn't count as healthy" do
    check(FINE)
    assert_predicate SiteWatch.current, :healthy?
    travel 1.hour
    assert_not_predicate SiteWatch.current, :healthy?
  end

  test "monitoring notes stay out of backups" do
    assert_not_includes DatabaseBackup.tables, "site_watches"
  end
end
