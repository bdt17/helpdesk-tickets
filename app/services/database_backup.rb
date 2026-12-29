# A complete, locked copy of the helpdesk's data, and the way back.
#
#   bytes, rows = DatabaseBackup.dump
#   DatabaseBackup.verify!(bytes, rows: rows)
#   DatabaseBackup.restore!(bytes)
#
# Every table except background jobs, caches and monitoring notes.
# Attachments are separate (FileBackup); their records are in here.
#
# Private notes and two-factor secrets are stored with keys that come from
# SECRET_KEY_BASE, which only Render has. The backup holds them readable
# inside its own encryption and restore! stores them again with the keys of
# wherever it runs, so BACKUP_KEY alone is enough to recover everything.
class DatabaseBackup
  class Error < StandardError; end

  FORMAT = 1
  SKIP = /\A(schema_migrations|ar_internal_metadata|solid_(queue|cache|cable)_.*|backup_runs|site_watches)\z/
  # Models with `encrypts` columns, by table.
  ENCRYPTED_MODELS = { "users" => "User" }.freeze

  class << self
    def tables
      connection.tables.grep_v(SKIP).sort
    end

    def dump
      payload = { format: FORMAT, created_at: Time.current.utc.iso8601, schema_version: schema_version, tables: {} }
      snapshot do
        tables.each do |table|
          result = connection.select_all("SELECT * FROM #{connection.quote_table_name(table)} ORDER BY 1")
          rows = result.to_a.map { |row| row.to_h { |column, value| [ column, portable(result, column, value) ] } }
          rows.each { |row| convert_encrypted!(table, row, :deserialize) }
          payload[:tables][table] = { columns: result.columns, rows: rows.map(&:values) }
        end
      end
      count = payload[:tables].values.sum { |data| data[:rows].size }
      [ BackupCipher.encrypt(ActiveSupport::Gzip.compress(payload.to_json)), count ]
    end

    # Opens a backup and checks it's complete, without touching the database.
    def verify!(bytes, rows:)
      payload = read(bytes)
      missing = tables - payload["tables"].keys
      raise Error, "the backup is missing #{missing.to_sentence}" if missing.any?

      found = payload["tables"].values.sum { |data| data["rows"].size }
      raise Error, "the backup has #{found} rows, not #{rows}" unless found == rows

      found
    end

    # Loads a backup into this database. Refuses if there's data already,
    # unless force: true, which replaces it. All or nothing.
    def restore!(bytes, force: false)
      payload = read(bytes)
      if payload["schema_version"].to_i > schema_version
        raise Error, "this backup is from a newer version of the app; deploy that version first"
      end

      names = payload["tables"].keys & tables
      connection.transaction do
        if tables.any? { |table| connection.select_value("SELECT 1 FROM #{connection.quote_table_name(table)} LIMIT 1") }
          raise Error, "this database already has data; restore into an empty one, or use FORCE=1 to replace it" unless force

          insert_order(tables).reverse_each { |table| connection.execute("DELETE FROM #{connection.quote_table_name(table)}") }
        end
        insert_order(names).each { |table| load_table(table, payload["tables"][table]) }
      end
      names.sum { |table| payload["tables"][table]["rows"].size }
    end

    # Parents before children, following foreign keys.
    def insert_order(names)
      parents = names.index_with { |table| connection.foreign_keys(table).map(&:to_table) & (names - [ table ]) }
      order = []
      visit = lambda do |table, path|
        next if order.include?(table) || path.include?(table)

        parents[table].each { |parent| visit.call(parent, path + [ table ]) }
        order << table
      end
      names.each { |table| visit.call(table, []) }
      order
    end

    private

    def connection
      ActiveRecord::Base.connection
    end

    def schema_version
      ActiveRecord::Base.connection_pool.migration_context.current_version
    end

    def read(bytes)
      payload = JSON.parse(ActiveSupport::Gzip.decompress(BackupCipher.decrypt(bytes)))
      raise Error, "unknown backup format #{payload["format"]}" unless payload["format"] == FORMAT

      payload
    end

    # Every table as it was at one moment, so a row added halfway through
    # can't end up without its parent. (SQLite, in tests, doesn't need it.)
    def snapshot(&block)
      return yield if connection.transaction_open? || connection.adapter_name != "PostgreSQL"

      connection.transaction(isolation: :repeatable_read, &block)
    end

    def portable(result, column, value)
      type = result.column_types[column]
      value = type.deserialize(value) if type && !value.nil?
      value.respond_to?(:utc) ? value.utc.iso8601(6) : value
    end

    def convert_encrypted!(table, row, direction)
      model = ENCRYPTED_MODELS[table]&.constantize or return
      model.encrypted_attributes.map(&:to_s).each do |column|
        next if row[column].nil?

        row[column] = model.type_for_attribute(column).public_send(direction, row[column])
      end
    rescue ActiveRecord::Encryption::Errors::Base
      raise Error, "couldn't read the encrypted columns in #{table}: has SECRET_KEY_BASE changed?"
    end

    def load_table(table, data)
      live = connection.columns(table).map(&:name)
      records = data["rows"].map do |values|
        row = data["columns"].zip(values).to_h.slice(*live) # ignores columns dropped since
        convert_encrypted!(table, row, :serialize)
        row
      end
      records.each_slice(500) { |slice| bare_model(table).insert_all!(slice, record_timestamps: false) }
      connection.reset_pk_sequence!(table) if connection.respond_to?(:reset_pk_sequence!) && live.include?("id")
    end

    # Just the table: no validations, callbacks or encryption.
    def bare_model(table)
      Class.new(ActiveRecord::Base) do
        self.table_name = table
        self.inheritance_column = nil
        define_singleton_method(:name) { "DatabaseBackup::Row" }
      end
    end
  end
end
