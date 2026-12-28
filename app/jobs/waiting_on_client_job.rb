# Hourly (config/recurring.yml), during business hours, for tickets with the
# "Waiting on client" status:
# - after 2 days, remind the client once
# - after 7 days, put the ticket back on staff's list and tell them, so a
#   client who never answers can't make a ticket disappear
# A client's reply takes the ticket off this status right away (see Comment).
class WaitingOnClientJob < ApplicationJob
  queue_as :default

  REMIND_AFTER = 2.days
  GIVE_UP_AFTER = 7.days

  def perform
    return unless BusinessHours.open?

    Ticket.waiting.where(waiting_since: ..GIVE_UP_AFTER.ago).includes(:assignee).find_each { |ticket| hand_back(ticket) }
    Ticket.waiting.where(waiting_since: ..REMIND_AFTER.ago, waiting_reminded_at: nil).includes(:user).find_each { |ticket| remind(ticket) }
  end

  private

  def hand_back(ticket)
    ticket.back_to_staff!
    TicketNotifier.staff_recipients(ticket).each do |person|
      TicketMailer.no_answer(ticket, person, GIVE_UP_AFTER.in_days.to_i).deliver_later
    end
  end

  def remind(ticket)
    ticket.update_columns(waiting_reminded_at: Time.current)
    return if ticket.user.nil? || ticket.user.staff? || !ticket.user.active?

    TicketMailer.answer_needed(ticket).deliver_later
  end
end
