class AddQuoteRequestedAtToTickets < ActiveRecord::Migration[8.1]
  def change
    # Set when the client asks for a replacement-equipment quote from the
    # ticket page; quote_sent_at when staff mark the quote as sent.
    add_column :tickets, :quote_requested_at, :datetime
    add_column :tickets, :quote_sent_at, :datetime
  end
end
