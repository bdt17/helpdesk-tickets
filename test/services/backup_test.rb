require "test_helper"
require "support/fake_bucket"

class BackupTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper
  include ActiveSupport::Testing::TimeHelpers

  SETTINGS = { "R2_BUCKET" => "b", "R2_ENDPOINT" => "https://r2.test", "R2_ACCESS_KEY_ID" => "a",
               "R2_SECRET_ACCESS_KEY" => "s", "BACKUP_KEY" => "k" * 40 }.freeze

  setup do
    @old = SETTINGS.keys.index_with { |name| ENV[name] }
    ENV.update(SETTINGS)
    @bucket = FakeBucket.new
    @ticket = Ticket.create!(title: "Printer jams", description: "Tray 2", user: users(:client))
    @ticket.attachments.attach(io: StringIO.new("file contents"), filename: "photo.txt", content_type: "text/plain")
    @blob = @ticket.attachments.first.blob
    users(:client).update!(staff_notes: "Alarm is by the back door")
  end

  teardown { @old.each { |name, value| ENV[name] = value } }

  def back_up
    BackupStore.stub(:client, @bucket) { NightlyBackupJob.perform_now }
    BackupRun.last
  end

  def contents
    DatabaseBackup.tables.index_with { |table| ActiveRecord::Base.connection.select_rows("SELECT * FROM #{table} ORDER BY 1") }
  end

  test "backs up, checks and restores everything" do
    otp = users(:agent).otp_secret
    before = contents
    run = back_up
    assert run.finished_at
    assert_operator run.files, :>=, 1
    assert_equal before.values.sum(&:size), run.rows
    everything = @bucket.objects.values.join
    [ "Printer jams", "file contents", "back door", users(:client).email ].each { |text| assert_not_includes everything, text }

    bytes = @bucket.objects[run.key]
    assert_raises(DatabaseBackup::Error) { DatabaseBackup.restore!(bytes) }
    @blob.service.delete(@blob.key)
    @ticket.update!(title: "Changed since")

    DatabaseBackup.restore!(bytes, force: true)
    BackupStore.stub(:client, @bucket) { assert_equal 1, FileBackup.restore![:files] }

    assert_equal "Printer jams", @ticket.reload.title
    assert_equal "file contents", @ticket.attachments.first.download
    assert_equal "Alarm is by the back door", User.find(users(:client).id).staff_notes
    assert_equal otp, User.find(users(:agent).id).otp_secret
    # Same data, except the encrypted columns, which get fresh ciphertext.
    same = before.keys - DatabaseBackup::ENCRYPTED_MODELS.keys
    assert_equal before.slice(*same), contents.slice(*same)
  end

  test "private notes are stored encrypted again after a restore" do
    run = back_up
    DatabaseBackup.restore!(@bucket.objects[run.key], force: true)
    raw = ActiveRecord::Base.connection.select_value("SELECT staff_notes FROM users WHERE id = #{users(:client).id}")
    assert_not_includes raw, "back door"
  end

  test "every model with encrypted columns is covered" do
    Rails.application.eager_load!
    encrypted = ApplicationRecord.descendants.select { |model| model.encrypted_attributes.present? }
    assert_equal DatabaseBackup::ENCRYPTED_MODELS, encrypted.to_h { |model| [ model.table_name, model.name ] }
  end

  test "attachments are uploaded once" do
    back_up
    assert_equal 1, @bucket.keys("files/").count { |key| key.end_with?(@blob.key) }
    assert_difference("@bucket.uploads", 1) do # just the database
      travel(1.minute) { back_up }
    end
  end

  test "a deleted attachment stays restorable for 30 days, then goes" do
    back_up
    key = @blob.key
    @ticket.attachments.first.purge
    back_up
    assert_empty @bucket.keys("files/").grep(/#{key}/)
    assert_equal 1, @bucket.keys("files-removed/").grep(/#{key}/).size
    travel(29.days) { back_up }
    assert_equal 1, @bucket.keys("files-removed/").grep(/#{key}/).size
    travel(31.days) { back_up }
    assert_empty @bucket.keys("files-removed/")
  end

  test "old database backups go after 30 days" do
    first = back_up.key
    travel(31.days) { back_up }
    assert_equal [ BackupRun.last.key ], @bucket.keys("backups/")
    assert_not_equal first, BackupRun.last.key
  end

  test "a file already lost from the disk is counted, not fatal" do
    @blob.service.delete(@blob.key)
    run = back_up
    assert_equal 1, run.missing_files
    assert run.finished_at
  end

  test "a copy that won't open fails, emails admins, and keeps the old ones" do
    old = back_up.key
    @bucket.damage = ->(data) { data[0..-5] }
    travel 31.days do
      assert_enqueued_emails_to_admins { assert_raises(BackupCipher::Error) { back_up } }
    end
    assert_includes @bucket.keys("backups/"), old
    assert_match "couldn't open it", BackupRun.last.error
    assert_nil BackupRun.last.finished_at
  end

  test "changing BACKUP_KEY uploads the attachments again under the new key" do
    back_up
    ENV["BACKUP_KEY"] = "n" * 40
    back_up
    assert_equal 2, @bucket.keys("files/").grep(/#{@blob.key}/).size
    BackupStore.stub(:client, @bucket) do
      @blob.service.delete(@blob.key)
      FileBackup.restore!
    end
    assert_equal "file contents", @blob.download
  end

  test "empty files survive the round trip" do
    assert_equal "", BackupCipher.decrypt(BackupCipher.encrypt(""))
  end

  test "setup problems are named without showing values" do
    assert_empty BackupStore.setup_problems(SETTINGS)
    assert_equal [ "BACKUP_KEY is 20 characters and needs at least 32" ], BackupStore.setup_problems(SETTINGS.merge("BACKUP_KEY" => "z" * 20))
    assert_match "nothing after it", BackupStore.setup_problems(SETTINGS.merge("R2_ENDPOINT" => "https://r2.test/b")).sole
    assert_equal 5, BackupStore.setup_problems({}).size
  end

  test "does nothing until set up" do
    ENV["BACKUP_KEY"] = nil
    assert_no_difference("BackupRun.count") { NightlyBackupJob.perform_now }
  end

  private

  def assert_enqueued_emails_to_admins(&block)
    assert_enqueued_jobs(User.admin.active.count, only: ActionMailer::MailDeliveryJob, &block)
  end
end
