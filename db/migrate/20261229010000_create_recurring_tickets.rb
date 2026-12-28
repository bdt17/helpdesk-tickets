# Tickets that open themselves on a schedule (see RecurringTicket).
class CreateRecurringTickets < ActiveRecord::Migration[8.1]
  def change
    create_table :recurring_tickets do |t|
      t.string :title, null: false
      t.text :description
      t.string :category
      t.string :priority, null: false, default: "medium"
      t.string :frequency, null: false, default: "monthly"
      t.date :next_on, null: false
      t.date :anchor_on, null: false
      t.boolean :active, null: false, default: true
      t.references :client, foreign_key: { to_table: :users }
      t.references :assignee, foreign_key: { to_table: :users }
      t.references :created_by, foreign_key: { to_table: :users }
      t.timestamps
    end
    add_index :recurring_tickets, [ :active, :next_on ]
    add_reference :tickets, :recurring_ticket, foreign_key: true
  end
end
