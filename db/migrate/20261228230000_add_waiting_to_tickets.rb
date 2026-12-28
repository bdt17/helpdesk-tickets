# "Waiting on client" status: when it started (the deadline is pushed back
# by that long afterwards) and when the client was reminded.
class AddWaitingToTickets < ActiveRecord::Migration[8.1]
  def change
    add_column :tickets, :waiting_since, :datetime
    add_column :tickets, :waiting_reminded_at, :datetime
    add_index :tickets, :waiting_since
  end
end
