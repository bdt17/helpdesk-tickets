# Hourly (config/recurring.yml): when a client has replied on a ticket and
# no one on staff has answered for NUDGE_AFTER_HOURS (default 4), remind
# the assignee - or the whole team if nobody's assigned. One reminder per
# client reply, and only during business hours.
class UnansweredReplyNudgeJob < ApplicationJob
  queue_as :default

  def self.wait
    hours = ENV["NUDGE_AFTER_HOURS"].to_f
    (hours.positive? ? hours : 4).hours
  end

  def perform
    return unless BusinessHours.open?

    Ticket.unresolved
          .where(awaiting_reply_since: ...self.class.wait.ago)
          .where("reply_nudged_at IS NULL OR reply_nudged_at < awaiting_reply_since")
          .includes(:assignee).find_each do |ticket|
      TicketNotifier.staff_recipients(ticket).each do |person|
        TicketMailer.reply_waiting(ticket, person).deliver_later
      end
      ticket.update_columns(reply_nudged_at: Time.current)
    end
  end
end
