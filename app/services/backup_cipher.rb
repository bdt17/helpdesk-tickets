# Locks and unlocks backup files with BACKUP_KEY (AES-256-GCM, which also
# detects any damage or tampering). The key never goes in the bucket.
class BackupCipher
  class Error < StandardError; end

  MAGIC = "HDB1".b.freeze

  class << self
    def encrypt(data, key = self.key)
      cipher = OpenSSL::Cipher.new("aes-256-gcm").encrypt
      cipher.key = key
      iv = cipher.random_iv
      # OpenSSL won't encrypt an empty string, and an attachment can be empty.
      body = (data.empty? ? "".b : cipher.update(data)) + cipher.final
      MAGIC + iv + cipher.auth_tag + body
    end

    def decrypt(blob, key = self.key)
      blob = blob.b
      raise Error, "not a helpdesk backup file" unless blob.start_with?(MAGIC) && blob.bytesize >= 32

      cipher = OpenSSL::Cipher.new("aes-256-gcm").decrypt
      cipher.key = key
      cipher.iv = blob[4, 12]
      cipher.auth_tag = blob[16, 16]
      body = blob[32..]
      (body.empty? ? "".b : cipher.update(body)) + cipher.final
    rescue OpenSSL::Cipher::CipherError
      raise Error, "couldn't open it: wrong BACKUP_KEY, or the file is damaged"
    end

    def key(env = ENV)
      raw = env["BACKUP_KEY"].to_s
      raise Error, "BACKUP_KEY is missing or shorter than #{BackupStore::KEY_LENGTH} characters" if raw.length < BackupStore::KEY_LENGTH

      OpenSSL::Digest::SHA256.digest(raw)
    end

    # Names the key without revealing it, so files locked with an older key
    # are recognised after BACKUP_KEY changes.
    def fingerprint
      OpenSSL::HMAC.hexdigest("SHA256", key, "fingerprint").first(12)
    end
  end
end
