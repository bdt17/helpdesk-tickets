# Quick-start buttons on the new-ticket page: each fills in the type,
# urgency, a summary and a short fill-in-the-blanks list, so common
# requests arrive complete. Plain links (?template=key), no JavaScript.
module TicketTemplate
  Definition = Struct.new(:key, :label, :icon, :title, :category, :priority, :description, keyword_init: true)

  ALL = [
    Definition.new(
      key: "outage", label: "Something's down", icon: "fa-triangle-exclamation",
      title: "Something's down", category: "network", priority: "high",
      description: <<~TEXT
        What's down (internet, email, printer, an app):
        Who is affected (just me / several people / everyone):
        When did it start:
        Error message, if any:
        What we've already tried:
      TEXT
    ),
    Definition.new(
      key: "login", label: "Password or login problem", icon: "fa-key",
      title: "Can't sign in", category: "access", priority: "medium",
      description: <<~TEXT
        Which account or app:
        What happens when you try (error message):
        Did it work before? When did it stop:
        Best phone number to verify it's you:
      TEXT
    ),
    Definition.new(
      key: "new_employee", label: "New employee setup", icon: "fa-user-plus",
      title: "New employee setup", category: "access", priority: "medium",
      description: <<~TEXT
        Name:
        Start date:
        Job title / department:
        Accounts needed (email, Microsoft 365, apps, shared drives):
        Computer needed? (yes / no, laptop or desktop):
        Phone or other equipment:
        Anything else:
      TEXT
    ),
    Definition.new(
      key: "order", label: "Order equipment", icon: "fa-cart-shopping",
      title: "Equipment order", category: "order", priority: "low",
      description: <<~TEXT
        What do you need:
        How many:
        Who is it for, and where will it be used:
        Preferred brand or model (if any):
        Needed by:
      TEXT
    ),
    Definition.new(
      key: "billing", label: "Billing question", icon: "fa-file-invoice",
      title: "Billing question", category: "billing", priority: "low",
      description: <<~TEXT
        Invoice number (if you have it):
        What looks wrong, or what you'd like changed:
      TEXT
    )
  ].freeze

  def self.find(key)
    ALL.find { |template| template.key == key.to_s }
  end

  # Ticket attributes for a template, with the urgency capped at what
  # this user may pick (only matters while paid plans are on).
  def self.attributes_for(key, user)
    template = find(key) or return {}
    ranks = Ticket.priorities.keys
    priority = [ template.priority, user.max_ticket_priority ].min_by { |p| ranks.index(p) }
    { title: template.title, category: template.category, priority: priority, description: template.description }
  end
end
