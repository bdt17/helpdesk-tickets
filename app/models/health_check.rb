# Is the app really working, not just answering? Used by the System health
# card on /reports and by /health/status, which bin/live-check reads hourly.
# /health/status is public, so results are only names and true/false, or
# "off" for backups that aren't switched on (worth seeing, but not an alert
# every hour).
class HealthCheck
  # Hourly jobs run at several points in each hour, so two quiet hours means
  # the scheduler has stopped.
  SCHEDULE_WINDOW = 2.hours

  # Jobs normally start within seconds. One left this long means nothing is
  # running them.
  STUCK_AFTER = 10.minutes

  def self.results
    {
      database: database?,
      background_jobs: jobs_running?,
      scheduled_jobs: schedule_running?,
      no_failed_jobs: no_recent_failures?,
      file_storage: storage_ready?,
      backups: backups_status,
      outgoing_email: ENV["SMTP_ADDRESS"].present?
    }
  end

  def self.database?
    ActiveRecord::Base.connection.select_value("SELECT 1").present?
  rescue ActiveRecord::ActiveRecordError
    false
  end

  def self.backups_status
    BackupStore.configured? ? BackupStore.current? : "off"
  rescue ActiveRecord::ActiveRecordError
    false
  end

  # A worker's heartbeat can carry on after it has stopped taking jobs, so
  # also look for jobs that should have started by now.
  def self.jobs_running?
    SolidQueue::Process.where(kind: "Worker", last_heartbeat_at: 5.minutes.ago..).exists? &&
      SolidQueue::ReadyExecution.where(created_at: ..STUCK_AFTER.ago).none? &&
      SolidQueue::ScheduledExecution.where(scheduled_at: ..STUCK_AFTER.ago).none?
  rescue ActiveRecord::ActiveRecordError
    false
  end

  def self.schedule_running?
    SolidQueue::RecurringExecution.where(run_at: SCHEDULE_WINDOW.ago..).exists?
  rescue ActiveRecord::ActiveRecordError
    false
  end

  # Jobs that gave up, e.g. an email that couldn't be sent. Only recent
  # ones, so an old failure doesn't raise the alarm for ever.
  def self.no_recent_failures?
    SolidQueue::FailedExecution.where(created_at: SCHEDULE_WINDOW.ago..).none?
  rescue ActiveRecord::ActiveRecordError
    false
  end

  # The setting alone isn't enough: with no disk attached there, every
  # upload and every incoming email fails.
  def self.storage_ready?
    root = ENV["ACTIVE_STORAGE_ROOT"].presence or return false
    FileUtils.mkdir_p(root)
    File.writable?(root)
  rescue SystemCallError
    false
  end
end
