require "test_helper"

class BackupsControllerTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  SETTINGS = { "R2_BUCKET" => "b", "R2_ENDPOINT" => "https://r2.test", "R2_ACCESS_KEY_ID" => "a",
               "R2_SECRET_ACCESS_KEY" => "s", "BACKUP_KEY" => "k" * 40 }.freeze

  setup do
    @old = SETTINGS.keys.index_with { |name| ENV[name] }
    ENV.update(SETTINGS)
  end

  teardown { @old.each { |name, value| ENV[name] = value } }

  test "an admin backs up now and sees the results" do
    sign_in users(:admin)
    assert_enqueued_with(job: NightlyBackupJob) { post backups_url }
    run = BackupRun.create!
    assert_no_enqueued_jobs(only: NightlyBackupJob) { post backups_url }
    assert_equal "A backup is already running.", flash[:notice]

    run.update!(created_at: 1.hour.ago)
    BackupRun.create!(finished_at: Time.current, bytes: 2048, rows: 12, files: 3, missing_files: 0)
    BackupRun.create!(error: "Access Denied")
    get reports_index_url
    assert_select "#backups form[action=?]", backups_path
    assert_select "#backups", /12 rows · 3 files\s+· opened and checked/
    assert_select "#backups", /Didn't finish/
    assert_select "#backups", /Failed: Access Denied/
    assert_select "li.health-check[data-ok=false]", text: /Nightly backups/

    BackupRun.create!(finished_at: Time.current, bytes: 2048, rows: 12, files: 3, missing_files: 0)
    get reports_index_url
    assert_select "li.health-check[data-ok=true]", text: /Nightly backups/
  end

  test "says what's missing" do
    ENV["BACKUP_KEY"] = "z" * 20
    sign_in users(:admin)
    get reports_index_url
    assert_select "#backups", /BACKUP_KEY is 20 characters and needs at least 32/
    assert_select "#backups form", count: 0
    assert_no_enqueued_jobs(only: NightlyBackupJob) { post backups_url }
    get health_status_url
    assert_equal "off", response.parsed_body["backups"]
  end

  test "the status page reports a missed backup" do
    BackupRun.create!(created_at: 3.days.ago, finished_at: 3.days.ago)
    get health_status_url
    assert_equal false, response.parsed_body["backups"]
    BackupRun.create!(finished_at: 1.hour.ago)
    get health_status_url
    assert_equal true, response.parsed_body["backups"]
  end

  test "admins only" do
    [ users(:agent), users(:client) ].each do |user|
      sign_in user
      assert_no_enqueued_jobs(only: NightlyBackupJob) { post backups_url }
      assert_response :redirect
    end
  end

  test "the failure email renders" do
    mail = SystemMailer.backup_failed(users(:admin), "Access Denied")
    assert_match "Access Denied", mail.text_part.body.to_s
    assert_match "/reports#backups", mail.html_part.body.to_s
  end
end
