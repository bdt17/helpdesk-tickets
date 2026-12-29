# What this app last saw when it checked the other one (see SiteWatch).
class CreateSiteWatches < ActiveRecord::Migration[8.1]
  def change
    create_table :site_watches do |t|
      t.string :name, null: false
      t.integer :failures, null: false, default: 0
      t.string :problem
      t.string :detail
      t.string :alerted_problem
      t.datetime :down_since
      t.datetime :checked_at
      t.timestamps
      t.index :name, unique: true
    end
  end
end
