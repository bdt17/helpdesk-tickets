# 2am Arizona (config/recurring.yml), or "Back up now" on Reports: a locked
# copy of the database and any new attachments to R2, then the database copy
# is downloaded again and checked. Old copies are only dropped after that,
# so a bad backup never replaces good ones.
class NightlyBackupJob < ApplicationJob
  queue_as :default

  def perform
    return unless BackupStore.configured?

    run = BackupRun.create!
    bytes, rows = DatabaseBackup.dump
    key = "#{BackupStore::PREFIX}helpdesk-#{Time.current.utc.strftime("%Y-%m-%d-%H%M%S")}.hdbackup"
    BackupStore.upload(key, bytes)
    DatabaseBackup.verify!(BackupStore.download(key), rows: rows)
    files = FileBackup.run!
    run.update!(key: key, bytes: bytes.bytesize, rows: rows, files: files[:files], missing_files: files[:missing], finished_at: Time.current)

    BackupStore.prune!
    FileBackup.prune!
    BackupRun.where(created_at: ...90.days.ago).delete_all
  rescue StandardError => error
    run&.update(error: "#{error.class}: #{error.message}".truncate(1000))
    User.admin.active.find_each { |admin| SystemMailer.backup_failed(admin, error.message.truncate(300)).deliver_later }
    raise
  end
end
