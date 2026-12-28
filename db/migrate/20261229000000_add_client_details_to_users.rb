# What staff keep about a client (see ClientsController). staff_notes is
# encrypted (User) and never shown to the client.
class AddClientDetailsToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :contact_name, :string
    add_column :users, :company_name, :string
    add_column :users, :phone, :string
    add_column :users, :staff_notes, :text
  end
end
