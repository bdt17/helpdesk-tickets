# Hourly (config/recurring.yml): opens the tickets that are due today, from
# 6am business time so alerts don't arrive overnight. Staff are emailed;
# the client isn't, but sees the ticket and hears when it's resolved.
class RecurringTicketsJob < ApplicationJob
  queue_as :default

  START_HOUR = 6

  def perform
    return if Time.current.in_time_zone(BusinessHours.time_zone).hour < START_HOUR

    RecurringTicket.due.find_each do |recurring|
      ticket = recurring.open_ticket! or next
      TicketNotifier.staff_recipients(ticket).each { |person| TicketMailer.new_ticket(ticket, person).deliver_later }
    rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotSaved => error
      # One bad schedule mustn't stop the rest; it's tried again next hour.
      Rails.error.report(error, handled: true, context: { recurring_ticket_id: recurring.id })
      Rails.logger.error "Recurring ticket #{recurring.id} couldn't open: #{error.message}"
    end
  end
end
