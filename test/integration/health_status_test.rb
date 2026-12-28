require "test_helper"

class HealthStatusTest < ActionDispatch::IntegrationTest
  setup do
    @storage = Dir.mktmpdir
    @old = ENV.to_h.slice("SMTP_ADDRESS", "ACTIVE_STORAGE_ROOT")
    ENV.update("SMTP_ADDRESS" => "smtp.example.com", "ACTIVE_STORAGE_ROOT" => @storage)
    @process = SolidQueue::Process.create!(kind: "Worker", name: "w1", pid: 1, last_heartbeat_at: Time.current)
    @job = SolidQueue::Job.create!(queue_name: "default", class_name: "WeeklySummaryJob", arguments: {})
    @run = SolidQueue::RecurringExecution.create!(job: @job, task_key: "weekly_summary", run_at: 1.hour.ago)
  end

  teardown do
    %w[SMTP_ADDRESS ACTIVE_STORAGE_ROOT].each { |key| ENV[key] = @old[key] }
    FileUtils.remove_entry(@storage)
  end

  def failing
    get health_status_url
    results = response.parsed_body
    assert_response results.values.all? ? :ok : :service_unavailable
    results.reject { |_, ok| ok }.keys
  end

  test "all good, without signing in" do
    assert_empty failing
    assert_equal "no-store", response.headers["Cache-Control"]
  end

  test "each problem is named" do
    @process.update!(last_heartbeat_at: 10.minutes.ago)
    assert_equal [ "background_jobs" ], failing
    @process.update!(last_heartbeat_at: Time.current)

    @run.update!(run_at: 3.hours.ago)
    assert_equal [ "scheduled_jobs" ], failing
    @run.update!(run_at: 5.minutes.ago)

    failed = SolidQueue::FailedExecution.create!(job: @job, error: "secret client detail")
    assert_equal [ "no_failed_jobs" ], failing
    assert_no_match "secret client detail", response.body
    failed.update!(created_at: 1.day.ago)

    ENV["SMTP_ADDRESS"] = nil
    ENV["ACTIVE_STORAGE_ROOT"] = "/proc/nope"
    assert_equal %w[file_storage outgoing_email], failing
  end
end
