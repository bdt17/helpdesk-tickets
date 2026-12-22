class AddSwapLeadIdToLeads < ActiveRecord::Migration[8.1]
  def change
    # Set once the lead has been copied into the Network Swap app.
    add_column :leads, :swap_lead_id, :integer
  end
end
