# The staff member who logged a ticket for a client (a phone call, a text).
# Null when the person who needs help opened it themselves.
class AddOpenedByToTickets < ActiveRecord::Migration[8.1]
  def change
    add_reference :tickets, :opened_by, foreign_key: { to_table: :users }
  end
end
