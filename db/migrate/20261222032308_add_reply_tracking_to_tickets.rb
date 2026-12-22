class AddReplyTrackingToTickets < ActiveRecord::Migration[8.1]
  def change
    # Set when the requester comments and staff haven't answered yet;
    # cleared by the next public staff comment. reply_nudged_at records
    # the reminder UnansweredReplyNudgeJob sent for it.
    add_column :tickets, :awaiting_reply_since, :datetime
    add_column :tickets, :reply_nudged_at, :datetime
    add_index :tickets, :awaiting_reply_since
  end
end
