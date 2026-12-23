# The numbers in the Monday email to admins (WeeklySummaryJob): what came
# in last week, what's waiting, and where money is - quote requests, new
# leads and billable time to invoice.
class WeeklySummary
  LIST_LIMIT = 8

  attr_reader :period

  def initialize(ending: Time.current)
    @period = (ending - 7.days)..ending
  end

  def stats
    new_tickets = Ticket.where(created_at: period)
    resolved = Ticket.where(resolved_at: period)
    rated = resolved.where.not(satisfaction_rating: nil)
    quotes = Ticket.where.not(quote_requested_at: nil).where(quote_sent_at: nil).order(:quote_requested_at)
    leads = Lead.not_spam.where(created_at: period).order(created_at: :desc)
    billable = TimeEntry.billable

    {
      period: period,
      new_tickets: new_tickets.count,
      new_by_type: new_tickets.group(:category).count
                              .sort_by { |_, count| -count }
                              .map { |category, count| [ Ticket.category_label(category) || "Not set", count ] },
      open_now: Ticket.unresolved.count,
      unassigned: Ticket.unresolved.where(assignee_id: nil).count,
      overdue: Ticket.overdue.order(:due_at).limit(LIST_LIMIT).to_a,
      overdue_count: Ticket.overdue.count,
      resolved: resolved.count,
      csat_average: rated.average(:satisfaction_rating)&.round(1),
      csat_responses: rated.count,
      quote_requests: quotes.limit(LIST_LIMIT).to_a,
      quote_request_count: quotes.count,
      leads: leads.limit(LIST_LIMIT).to_a,
      lead_count: leads.count,
      leads_waiting: Lead.where(status: "new").count,
      billable_minutes_week: billable.where(worked_on: period.begin.to_date..period.end.to_date).sum(:minutes),
      billable_minutes_month: billable.where(worked_on: Date.current.beginning_of_month..Date.current).sum(:minutes),
      hourly_rate: TimeEntry.hourly_rate
    }
  end
end
