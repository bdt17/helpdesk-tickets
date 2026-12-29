class Ticket < ApplicationRecord
  # What a ticket is about. Not just IT: clients and sales also use the
  # helpdesk for questions, orders and billing (see CATEGORY_GROUPS).
  CATEGORY_LABELS = {
    "hardware" => "Hardware",
    "software" => "Software",
    "network" => "Network & Wi-Fi",
    "access" => "Accounts & access",
    "sales" => "Sales question",
    "order" => "Order / new equipment",
    "billing" => "Billing question",
    "other" => "Something else"
  }.freeze
  CATEGORIES = CATEGORY_LABELS.keys.freeze
  CATEGORY_GROUPS = {
    "IT support" => %w[hardware software network access],
    "Sales & account" => %w[sales order billing],
    "Other" => %w[other]
  }.freeze
  SLA_WINDOWS = { critical: 4.hours, high: 24.hours, medium: 3.days, low: 7.days }.freeze

  # Deliberately excludes SVG and HTML even though browsers can display
  # them - both can carry an embedded script, and this app serves
  # attachments back out to other users (staff viewing a client's
  # upload), so inline XSS via a "screenshot" is a real risk worth closing
  # off rather than a theoretical one.
  ALLOWED_ATTACHMENT_TYPES = %w[image/png image/jpeg image/gif image/webp application/pdf text/plain].freeze
  MAX_ATTACHMENTS = 5
  MAX_ATTACHMENT_SIZE = 10.megabytes

  belongs_to :user
  belongs_to :assignee, class_name: "User", optional: true
  # Staff who logged it for the client; nil when they opened it themselves.
  belongs_to :opened_by, class_name: "User", optional: true
  # Set when it opened itself on a schedule.
  belongs_to :recurring_ticket, optional: true
  has_many :comments, dependent: :destroy
  has_many :time_entries, dependent: :destroy
  has_many_attached :attachments

  enum :status, { open: "open", in_progress: "in_progress", waiting: "waiting", resolved: "resolved", closed: "closed" }, default: :open
  enum :priority, { low: "low", medium: "medium", high: "high", critical: "critical" }, default: :medium

  validates :title, presence: true
  validates :category, inclusion: { in: CATEGORIES }, allow_nil: true
  validates :satisfaction_rating, inclusion: { in: 1..5 }, allow_nil: true

  # Categories where old or failing equipment is the usual cause, so the
  # client is offered a replacement quote (see QuoteRequestsController).
  QUOTE_CATEGORIES = %w[hardware network order].freeze

  def self.category_label(key)
    CATEGORY_LABELS[key.to_s] || key.to_s.humanize.presence
  end

  def category_label
    self.class.category_label(category)
  end

  # For grouped <select>s: [["IT support", [["Hardware", "hardware"], ...]], ...]
  def self.grouped_category_options
    CATEGORY_GROUPS.map { |group, keys| [ group, keys.map { |key| [ CATEGORY_LABELS[key], key ] } ] }
  end

  def quote_offer?
    QUOTE_CATEGORIES.include?(category) && quote_requested_at.nil? && quote_sent_at.nil?
  end

  # Asked for and not yet sent.
  def quote_requested?
    quote_requested_at.present? && quote_sent_at.nil?
  end

  # The related ticket in the Network Swap app. People paste it as "123",
  # "#123" or "Swap #123"; only the number is kept.
  normalizes :swap_ticket_number, with: ->(value) { value.to_s.strip.sub(/\A(swap(\s*ticket)?)?\s*#?\s*/i, "").presence }
  validates :swap_ticket_number, format: { with: /\A\d{1,9}\z/, message: "should be a Network Swap ticket number, like 123" }, allow_nil: true
  validate :priority_allowed_by_plan, if: :will_save_change_to_priority?
  validate :within_monthly_ticket_limit, on: :create
  validate :attachments_are_valid, if: -> { attachments.attached? }

  scope :unresolved, -> { where.not(status: [ :resolved, :closed ]) }
  # Unresolved and ours to act on: not waiting for the client's answer.
  scope :with_staff, -> { unresolved.where.not(status: :waiting) }
  scope :overdue, -> { with_staff.where.not(due_at: nil).where("due_at < ?", Time.current) }

  # The category <select> renders include_blank: true (see
  # tickets/_form.html.erb), which submits "" rather than omitting the
  # param entirely - without this, every ticket left uncategorized (the
  # case the AI-categorization hint text actively encourages) fails
  # validation with "Category is not included in the list" and can never
  # be created at all. Runs before the inclusion validation below, not
  # instead of it, so a real bogus value is still rejected.
  before_validation :nilify_blank_category

  before_create :consume_extra_ticket_credit
  before_save :set_resolved_at, if: :will_save_change_to_status?
  before_save :clear_escalation_on_reopen, if: :will_save_change_to_status?
  before_save :pause_deadline_while_waiting, if: :will_save_change_to_status?
  # On create too: medium is the default, so it never counts as a change.
  before_save :set_due_at, if: -> { will_save_change_to_priority? || (new_record? && due_at.nil?) }
  after_create_commit :enqueue_ai_categorization, if: -> { category.blank? }

  def overdue?
    due_at.present? && due_at < Time.current && !waiting? && !resolved? && !closed?
  end

  # The client answered, or never did: it's staff's turn again.
  def back_to_staff!
    self.status = assignee_id ? :in_progress : :open
    save!(validate: false)
  end

  def rateable?
    (resolved? || closed?) && satisfaction_rating.nil?
  end

  # What the client is told about when we'll reply.
  def reply_promise
    return "We'll reply as soon as we can, most urgent first." unless Plan.reply_times_promised?

    "We aim to respond within #{SLA_WINDOWS.fetch(priority.to_sym).inspect}."
  end

  private

  def nilify_blank_category
    self.category = nil if category.blank?
  end

  # Enforces the priority ceiling each plan tier's copy promises (see
  # Plan::Definition#max_priority) — e.g. only the Priority plan actually
  # unlocks "critical". Only fires when priority is actually being set
  # (see the `if:` above), so an unrelated edit — a status change, a
  # comment — never gets blocked retroactively by a ticket that predates
  # a downgrade, and only client-role tickets are plan-limited at all.
  def priority_allowed_by_plan
    return if user.nil?

    cap = user.max_ticket_priority
    priority_ranks = self.class.priorities.keys
    return if priority_ranks.index(priority) <= priority_ranks.index(cap)

    plan_name = user.plan_definition&.name || "current"
    errors.add(:priority, "of #{priority} exceeds the #{plan_name} plan's limit (up to #{cap})")
  end

  # The enforced side of Plan#monthly_ticket_limit / the free tier - the
  # controller also redirects to billing before the form is even shown,
  # this is what stops a direct POST.
  def within_monthly_ticket_limit
    return if user.nil? || !user.ticket_limit_reached?

    errors.add(:base, "You've used all #{user.monthly_ticket_limit} tickets included this month. Upgrade your plan to file more.")
  end

  # Past the allowance, a ticket uses up one purchased credit. The
  # conditional UPDATE is what makes this safe if two teammates file at the
  # same moment with one credit left: only one decrement can succeed.
  def consume_extra_ticket_credit
    return unless user&.over_ticket_allowance?

    used = Organization.where(id: user.organization_id).where("extra_ticket_credits > 0")
                       .update_all("extra_ticket_credits = extra_ticket_credits - 1")
    return if used == 1

    errors.add(:base, "You've used all your tickets for this month.")
    throw :abort
  end

  # Only checks the content type the browser declared on upload, not the
  # file's actual bytes - fine for a support tool where the worst case is
  # a client mislabeling their own file, but worth knowing if this ever
  # needs to withstand a deliberately malicious upload.
  def attachments_are_valid
    if attachments.count > MAX_ATTACHMENTS
      errors.add(:attachments, "cannot include more than #{MAX_ATTACHMENTS} files")
    end

    attachments.each do |attachment|
      unless ALLOWED_ATTACHMENT_TYPES.include?(attachment.content_type)
        errors.add(:attachments, "'#{attachment.filename}' must be an image, PDF, or plain text file")
      end

      if attachment.byte_size > MAX_ATTACHMENT_SIZE
        errors.add(:attachments, "'#{attachment.filename}' is too large (max #{MAX_ATTACHMENT_SIZE / 1.megabyte}MB)")
      end
    end
  end

  def set_resolved_at
    self.resolved_at = (resolved? || closed?) ? Time.current : nil
  end

  def clear_escalation_on_reopen
    old_status, new_status = status_change_to_be_saved
    was_closed = %w[resolved closed].include?(old_status)
    reopening = %w[open in_progress].include?(new_status)
    self.escalated_at = nil if was_closed && reopening
  end

  # The response clock stops while we wait for the client, so the deadline
  # moves back by however long that took.
  def pause_deadline_while_waiting
    if waiting?
      self.waiting_since = Time.current
      self.waiting_reminded_at = nil
    elsif waiting_since
      self.due_at += Time.current - waiting_since if due_at
      self.waiting_since = nil
    end
  end

  def set_due_at
    self.due_at = Time.current + SLA_WINDOWS.fetch(priority.to_sym)
  end

  def enqueue_ai_categorization
    TicketCategorizationJob.perform_later(id)
  end
end
