# Attachments live on Render's disk, not in the database. Each is uploaded
# once, locked like the database backup, then downloaded and compared.
class FileBackup
  PREFIX = "files/".freeze
  REMOVED = "files-removed/".freeze

  class << self
    # Returns { files:, missing: }. Missing means the record exists but the
    # file was already gone, e.g. uploaded before the disk was added.
    def run!
      stored = BackupStore.list(folder).map(&:key).to_set
      counts = { files: 0, missing: 0 }
      ActiveStorage::Blob.find_each do |blob|
        store(blob) unless stored.include?(folder + blob.key)
        counts[:files] += 1
      rescue ActiveStorage::FileNotFoundError
        counts[:missing] += 1
      end
      counts
    end

    # Files deleted from the helpdesk stay for 30 days, because older
    # database backups still mention them, and are then gone for good.
    def prune!
      stored = BackupStore.list(PREFIX)
      live = ActiveStorage::Blob.pluck(:key).to_set
      stored.each do |object|
        if !object.key.start_with?(folder) # locked with an older BACKUP_KEY
          BackupStore.delete(object.key) if object.last_modified < BackupStore::KEEP.ago
        elsif !live.include?(object.key.delete_prefix(folder))
          BackupStore.upload(REMOVED + object.key.delete_prefix(PREFIX), BackupStore.download(object.key))
          BackupStore.delete(object.key)
        end
      end
      BackupStore.prune!(REMOVED)
    end

    # After DatabaseBackup.restore!: fetches the files its records mention.
    def restore!
      available = (BackupStore.list(folder) + BackupStore.list(REMOVED + own_folder)).map(&:key).to_set
      counts = { files: 0, missing: 0 }
      ActiveStorage::Blob.find_each do |blob|
        next if blob.service.exist?(blob.key)

        name = [ folder + blob.key, REMOVED + own_folder + blob.key ].find { |key| available.include?(key) }
        next counts[:missing] += 1 unless name

        blob.service.upload(blob.key, StringIO.new(BackupCipher.decrypt(BackupStore.download(name))), checksum: blob.checksum)
        counts[:files] += 1
      end
      counts
    end

    private

    def own_folder
      "#{BackupCipher.fingerprint}/"
    end

    def folder
      PREFIX + own_folder
    end

    def store(blob)
      data = blob.download
      BackupStore.upload(folder + blob.key, BackupCipher.encrypt(data))
      return if BackupCipher.decrypt(BackupStore.download(folder + blob.key)) == data

      raise BackupCipher::Error, "an attachment came back different after uploading"
    end
  end
end
