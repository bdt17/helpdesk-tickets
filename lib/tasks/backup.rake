# See docs/BACKUPS.md.
namespace :backup do
  desc "Back up now"
  task now: :environment do
    abort "Backups aren't set up yet: #{BackupStore.setup_problems.to_sentence}." unless BackupStore.configured?
    NightlyBackupJob.perform_now
    run = BackupRun.last
    puts "Done: #{run.key} (#{run.rows} rows, #{run.files} files), opened and checked"
  end

  desc "List the backups in the bucket"
  task list: :environment do
    BackupStore.list.each { |object| puts "#{object.key}  #{object.size} bytes" }
  end

  desc "Restore a backup into an EMPTY database: backup:restore[name], or the newest. FORCE=1 replaces existing data"
  task :restore, [ :key ] => :environment do |_, args|
    key = args[:key].presence || BackupStore.list.last&.key or abort "There are no backups in the bucket."
    if ENV["FORCE"] == "1"
      print "This REPLACES everything in #{ActiveRecord::Base.connection.current_database} with #{key}. Type YES to continue: "
      abort "Cancelled." unless $stdin.gets.to_s.strip == "YES"
    end
    begin
      rows = DatabaseBackup.restore!(BackupStore.download(key), force: ENV["FORCE"] == "1")
    rescue DatabaseBackup::Error, BackupCipher::Error => error
      abort "Nothing was changed: #{error.message}"
    end
    files = FileBackup.restore!
    puts "Restored #{rows} rows and #{files[:files]} files from #{key}."
    puts "#{files[:missing]} files weren't in the backup." if files[:missing].positive?
  end
end
