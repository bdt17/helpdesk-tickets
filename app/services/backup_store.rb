# Where backups live: a private Cloudflare R2 bucket.
#   backups/        the database, one file a night, kept 30 days
#   files/          attachments, each uploaded once
#   files-removed/  attachments deleted from the helpdesk, kept 30 more days
class BackupStore
  PREFIX = "backups/".freeze
  KEEP = 30.days
  KEY_LENGTH = 32
  R2_SETTINGS = %w[R2_BUCKET R2_ENDPOINT R2_ACCESS_KEY_ID R2_SECRET_ACCESS_KEY].freeze
  # A nightly run has clearly been missed after this long.
  LATE_AFTER = 36.hours

  class << self
    def configured?(env = ENV)
      setup_problems(env).empty?
    end

    # What's stopping backups, in plain words. Never includes a value.
    def setup_problems(env = ENV)
      problems = R2_SETTINGS.select { |name| env[name].blank? }.map { |name| "#{name} is missing" }
      if env["R2_ENDPOINT"].to_s.match?(%r{\Ahttps?://[^/]+/.+})
        problems << "R2_ENDPOINT must end at .r2.cloudflarestorage.com, with nothing after it"
      end
      length = env["BACKUP_KEY"].to_s.length
      if length.zero?
        problems << "BACKUP_KEY is missing"
      elsif length < KEY_LENGTH
        problems << "BACKUP_KEY is #{length} characters and needs at least #{KEY_LENGTH}"
      end
      problems
    end

    def last_backup_at
      BackupRun.succeeded.maximum(:finished_at)
    end

    # The latest try worked and is recent, or backups were only just switched on.
    def current?
      return false if BackupRun.order(:created_at).last&.error

      last = last_backup_at
      last ? last > LATE_AFTER.ago : BackupRun.where(created_at: ...LATE_AFTER.ago).none?
    end

    def upload(key, bytes)
      client.put_object(bucket: bucket, key: key, body: bytes, content_type: "application/octet-stream")
    end

    def download(key)
      client.get_object(bucket: bucket, key: key).body.read
    end

    def delete(key)
      client.delete_object(bucket: bucket, key: key)
    end

    # Every object under the prefix, oldest first (R2 answers 1,000 at a time).
    def list(prefix = PREFIX)
      client.list_objects_v2(bucket: bucket, prefix: prefix).flat_map { |page| page.contents.to_a }.sort_by(&:last_modified)
    end

    def prune!(prefix = PREFIX)
      list(prefix).each { |object| delete(object.key) if object.last_modified < KEEP.ago }
    end

    def client
      require "aws-sdk-s3"
      Aws::S3::Client.new(
        endpoint: ENV["R2_ENDPOINT"], region: "auto", force_path_style: true,
        access_key_id: ENV["R2_ACCESS_KEY_ID"], secret_access_key: ENV["R2_SECRET_ACCESS_KEY"],
        # Newer SDKs add checksums that R2 doesn't always accept.
        request_checksum_calculation: "when_required", response_checksum_validation: "when_required"
      )
    end

    private

    def bucket
      ENV["R2_BUCKET"]
    end
  end
end
