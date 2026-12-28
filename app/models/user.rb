class User < ApplicationRecord
  devise :database_authenticatable, :recoverable, :rememberable, :validatable, :lockable, :registerable
  # After `devise` so its overrides of Devise's lockable methods win.
  include TwoFactorAuthenticatable

  enum :role, { employee: "employee", agent: "agent", admin: "admin", client: "client" }, default: :employee
  enum :status, { disabled: 0, active: 1 }, default: :active

  # Only meaningful for client-role users: which seat they hold in their
  # Organization's subscription (Phase 12, matches the plain-string +
  # inclusion-validation pattern Ticket::CATEGORIES already uses, rather
  # than another enum). Every other role has no organization at all.
  ORG_ROLES = %w[owner member].freeze
  validates :org_role, inclusion: { in: ORG_ROLES }, allow_nil: true

  belongs_to :organization, optional: true
  has_many :tickets, dependent: :nullify
  has_many :assigned_tickets, class_name: "Ticket", foreign_key: :assignee_id, dependent: :nullify
  has_many :recurring_tickets, foreign_key: :client_id, dependent: :destroy
  has_many :created_recurring_tickets, class_name: "RecurringTicket", foreign_key: :created_by_id, dependent: :nullify
  has_many :assigned_recurring_tickets, class_name: "RecurringTicket", foreign_key: :assignee_id, dependent: :nullify
  has_many :logged_tickets, class_name: "Ticket", foreign_key: :opened_by_id, dependent: :nullify
  has_many :comments, dependent: :destroy
  # Deleting a technician removes their logged time too (disable them
  # instead to keep it - see Admin::UsersController).
  has_many :time_entries, dependent: :destroy

  # IDs of users with any history - tickets filed or assigned, comments,
  # logged time or announcements. Only users outside this set may be
  # deleted (Admin::UsersController#destroy); everyone else is disabled.
  def self.ids_with_history
    [
      Ticket.distinct.pluck(:user_id), Ticket.where.not(assignee_id: nil).distinct.pluck(:assignee_id),
      Ticket.where.not(opened_by_id: nil).distinct.pluck(:opened_by_id),
      *RecurringTicket.pluck(:client_id, :assignee_id, :created_by_id),
      Comment.distinct.pluck(:user_id), TimeEntry.distinct.pluck(:user_id),
      Announcement.where.not(created_by_id: nil).distinct.pluck(:created_by_id)
    ].flatten.compact.to_set
  end

  def unused?
    organization_id.nil? && !recurring_tickets.exists? && !created_recurring_tickets.exists? &&
      !assigned_recurring_tickets.exists? && !tickets.exists? && !assigned_tickets.exists? && !logged_tickets.exists? &&
      !comments.exists? && !time_entries.exists? && !Announcement.exists?(created_by_id: id)
  end

  # Contact details and notes staff keep about a client (ClientsController).
  # The notes are encrypted at rest and never shown to the client.
  encrypts :staff_notes
  normalizes :contact_name, :company_name, :phone, with: ->(value) { value.squish.presence }
  validates :contact_name, :company_name, length: { maximum: 100 }
  validates :phone, length: { maximum: 40 }
  validates :staff_notes, length: { maximum: 5000 }

  # By name, company, email, or phone number however it was typed.
  scope :search_clients, ->(query) {
    next all if query.blank?

    digits = query.gsub(/\D/, "")
    text = "%#{sanitize_sql_like(query.downcase)}%"
    found = where("LOWER(email) LIKE :text OR LOWER(contact_name) LIKE :text OR LOWER(company_name) LIKE :text", text: text)
    next found if digits.length < 3

    found.or(where("REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(phone, ' ', ''), '-', ''), '(', ''), ')', ''), '.', '') LIKE ?", "%#{digits}%"))
  }

  def client_name
    contact_name.presence || company_label || email
  end

  def company_label
    company_name.presence || organization&.name.presence
  end

  scope :staff, -> { where(role: [ :agent, :admin ]) }

  def staff?
    agent? || admin?
  end

  # Devise calls this to decide whether a disabled account may authenticate,
  # independent of the lockable failed-attempts lock.
  def active_for_authentication?
    super && active?
  end

  def inactive_message
    active? ? super : :account_disabled
  end

  # Team invites reuse Devise's reset-password token as the "set your
  # password" link, but the normal 6-hour reset window is far too short for
  # an invite someone may not open until tomorrow.
  INVITE_LINK_VALIDITY = 7.days

  def send_team_invite(inviter)
    UserMailer.team_invite(self, inviter, start_invitation!).deliver_later
  end

  # Same idea for staff added at /admin/users (no organization involved).
  def send_staff_invite(inviter)
    UserMailer.staff_invite(self, inviter, start_invitation!).deliver_later
  end

  # Staff logging a ticket for a client who called: the existing account, or
  # a new, unsaved client one (random password; they set their own from the
  # link in the ticket email).
  def self.find_or_build_client(email)
    email = email.to_s.strip.downcase
    find_by(email: email) || begin
      temp_password = SecureRandom.hex(16)
      new(email: email, role: :client, password: temp_password, password_confirmation: temp_password)
    end
  end

  # To the client a staff member just logged a ticket for. Anyone who hasn't
  # set a password yet gets a fresh link to do it.
  def send_ticket_logged(ticket)
    token = start_invitation! if invitation_pending?
    TicketMailer.logged_for_client(ticket, token).deliver_later
  end

  def reset_password_period_valid?
    return super unless invitation_pending?

    reset_password_sent_at.present? && reset_password_sent_at.utc >= INVITE_LINK_VALIDITY.ago.utc
  end

  # Setting a password through the link accepts the invite.
  def reset_password(new_password, new_password_confirmation)
    self.invitation_pending = false if new_password.present?
    super
  end

  def start_invitation!
    update!(invitation_pending: true)
    send(:set_reset_password_token)
  end
  private :start_invitation!

  # Billing lives on Organization, not User (Phase 12) - a client with no
  # organization yet (never subscribed) is simply not subscribed.
  def subscribed?
    organization&.subscribed? || false
  end

  def plan_definition
    organization&.plan_definition
  end

  # The highest Ticket priority this user's own tickets may be set to (see
  # Ticket#priority_allowed_by_plan). Only client-role tickets are
  # plan-limited at all - internal tickets filed by staff/employees aren't
  # tied to a paid plan, so "critical" here just means "no cap". An
  # unsubscribed client (never paid, or lapsed) doesn't get the "high"
  # ceiling Basic itself has to be purchased to unlock.
  def max_ticket_priority
    return "critical" unless client? && Plan.billing_enabled?

    subscribed? ? (plan_definition&.max_priority || "medium") : "medium"
  end

  # Ticket volume allowed per calendar month (Plan#monthly_ticket_limit),
  # shared across the whole organization the same way seats are. nil means
  # unlimited - every non-client role, and plans with no cap.
  def monthly_ticket_limit
    return nil unless client? && Plan.billing_enabled?

    subscribed? ? plan_definition&.monthly_ticket_limit : Plan.free_tickets_per_month
  end

  def tickets_filed_this_month
    filers = organization ? organization.users : User.where(id: id)
    Ticket.where(user: filers).where(created_at: Time.current.beginning_of_month..).count
  end

  # Past the monthly allowance - from here each new ticket needs one of
  # the organization's purchased extra-ticket credits.
  def over_ticket_allowance?
    limit = monthly_ticket_limit
    limit.present? && tickets_filed_this_month >= limit
  end

  def extra_ticket_credits
    organization&.extra_ticket_credits.to_i
  end

  def ticket_limit_reached?
    over_ticket_allowance? && extra_ticket_credits <= 0
  end

  def org_owner?
    org_role == "owner"
  end

  def teammates
    return User.none unless organization

    organization.users.where.not(id: id)
  end
end
