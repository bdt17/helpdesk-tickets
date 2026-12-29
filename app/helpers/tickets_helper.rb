module TicketsHelper
  # Sidebar tips on the new-ticket page, switched by request type (see
  # ticket_tips_controller.js). Types not listed use "it".
  TICKET_TIPS = {
    "it" => [ "Tips for a faster fix", [
      "What were you trying to do, and what happened instead?",
      "Copy the exact error message, or attach a screenshot.",
      "When did it start? Does it affect just you or everyone?",
      "Which computer, app or location is involved?"
    ] ],
    "sales" => [ "Tips for a quick answer", [
      "What are you looking to do or fix in your business?",
      "How many people or locations does it involve?",
      "Any budget or deadline we should know about?",
      "Best way and time to reach you?"
    ] ],
    "order" => [ "Tips for an accurate quote", [
      "What do you need, and how many?",
      "Who is it for, and where will it be used?",
      "Any brand, model or spec you prefer?",
      "When do you need it by?"
    ] ],
    "billing" => [ "Tips for a quick answer", [
      "Which invoice or charge is it about? Include the number if you have it.",
      "What looks wrong, or what would you like changed?",
      "Attach the invoice or a screenshot if you can."
    ] ]
  }.freeze

  def ticket_tip_group(category)
    TICKET_TIPS.key?(category.to_s) ? category.to_s : "it"
  end

  # Staff link from a helpdesk ticket to the matching ticket in the Network
  # Swap app. NETWORK_SWAP_URL overrides the address (e.g. a custom domain).
  def network_swap_ticket_url(number)
    NetworkSwap.ticket_url(number)
  end

  STATUS_BADGE_CLASSES = {
    "open" => "bg-primary",
    "in_progress" => "bg-info text-dark",
    "waiting" => "bg-warning text-dark",
    "resolved" => "bg-success",
    "closed" => "bg-secondary"
  }.freeze

  PRIORITY_BADGE_CLASSES = {
    "low" => "bg-secondary",
    "medium" => "bg-info text-dark",
    "high" => "bg-warning text-dark",
    "critical" => "bg-danger"
  }.freeze

  URGENCY_LABELS = {
    "low" => "Low - a question or minor annoyance",
    "medium" => "Normal - something isn't working right",
    "high" => "High - I can't get my work done",
    "critical" => "Business down - nobody can work"
  }.freeze

  # [label, value] pairs for the new-ticket urgency select, capped at what
  # the filer's plan allows (User#max_ticket_priority) so nobody is offered
  # an option the validation would then reject. Defaults to "medium".
  def urgency_options_for(user)
    allowed = Ticket.priorities.keys
    allowed = allowed.first(allowed.index(user.max_ticket_priority) + 1)
    return allowed.map { |priority| [ URGENCY_LABELS.fetch(priority), priority ] } unless Plan.reply_times_promised?

    allowed.map do |priority|
      window = Ticket::SLA_WINDOWS.fetch(priority.to_sym).inspect
      [ "#{URGENCY_LABELS.fetch(priority)} (response within #{window})", priority ]
    end
  end

  # Deadlines and "overdue" are for staff, unless we promised clients a time.
  def show_deadlines? = current_user.staff? || Plan.reply_times_promised?

  # Clients see "Waiting on you" for what staff call "Waiting on client".
  def ticket_status_label(status)
    return status.to_s.humanize unless status.to_s == "waiting"

    current_user.staff? ? "Waiting on client" : "Waiting on you"
  end

  def ticket_status_badge_class(status)
    STATUS_BADGE_CLASSES.fetch(status.to_s, "bg-secondary")
  end

  def ticket_priority_badge_class(priority)
    PRIORITY_BADGE_CLASSES.fetch(priority.to_s, "bg-secondary")
  end
end
