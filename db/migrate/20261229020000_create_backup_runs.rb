# One row per backup attempt (see NightlyBackupJob).
class CreateBackupRuns < ActiveRecord::Migration[8.1]
  def change
    create_table :backup_runs do |t|
      t.string :key
      t.bigint :bytes
      t.integer :rows
      t.integer :files
      t.integer :missing_files
      t.datetime :finished_at
      t.text :error
      t.timestamps
    end
  end
end
