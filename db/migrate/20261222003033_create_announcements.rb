class CreateAnnouncements < ActiveRecord::Migration[8.1]
  def change
    create_table :announcements do |t|
      t.text :message, null: false
      t.string :level, null: false, default: "info"
      t.boolean :active, null: false, default: true
      t.datetime :expires_at
      t.references :created_by, foreign_key: { to_table: :users }, null: true

      t.timestamps
    end
    add_index :announcements, [ :active, :expires_at ]
  end
end
