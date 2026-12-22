class AddSwapTicketNumberToTickets < ActiveRecord::Migration[8.1]
  def change
    # The matching ticket number in the Network Swap app (its /swaps/:id),
    # so a request can be traced across both systems.
    add_column :tickets, :swap_ticket_number, :string
    add_index :tickets, :swap_ticket_number
  end
end
