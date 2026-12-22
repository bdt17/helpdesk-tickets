class AddBillableToTimeEntries < ActiveRecord::Migration[8.1]
  def change
    # Time to invoice the client for (through the Network Swap app),
    # as opposed to internal or goodwill time.
    add_column :time_entries, :billable, :boolean, null: false, default: false
  end
end
