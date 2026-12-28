# Work that comes round again ("Check backups", monthly): on each due date
# RecurringTicketsJob opens a normal ticket from it. With a client set, the
# ticket is theirs, so they can see the work and hear when it's done.
class RecurringTicket < ApplicationRecord
  # frequency => [ months, days ] between tickets
  FREQUENCIES = {
    "weekly" => [ 0, 7 ], "every_2_weeks" => [ 0, 14 ], "monthly" => [ 1, 0 ],
    "quarterly" => [ 3, 0 ], "yearly" => [ 12, 0 ]
  }.freeze

  belongs_to :client, class_name: "User", optional: true
  belongs_to :assignee, class_name: "User", optional: true
  belongs_to :created_by, class_name: "User", optional: true
  has_many :tickets, dependent: :nullify

  validates :title, presence: true, length: { maximum: 200 }
  validates :description, length: { maximum: 10_000 }
  validates :frequency, inclusion: { in: FREQUENCIES.keys }
  validates :priority, inclusion: { in: Ticket.priorities.keys }
  validates :category, inclusion: { in: Ticket::CATEGORIES }, allow_nil: true
  validates :next_on, presence: true
  validates :next_on, comparison: { greater_than_or_equal_to: -> { today }, message: "can't be in the past" },
                      if: -> { next_on.present? && will_save_change_to_next_on? }
  validate :people_are_the_right_kind

  normalizes :category, with: ->(value) { value.presence }

  # Dates are counted from the one staff picked, so "monthly from Jan 31"
  # goes Feb 28, Mar 31 rather than sliding to the 28th for good.
  before_validation -> { self.anchor_on = next_on }, if: :will_save_change_to_next_on?

  scope :due, -> { where(active: true, next_on: ..today) }

  # The business's date, not UTC's.
  def self.today
    BusinessHours.time_zone.today
  end

  def frequency_label
    frequency.humanize
  end

  # A disabled client's schedule waits until they're enabled again.
  def on_hold?
    client.present? && !client.active?
  end

  # Opens the ticket and moves on to the next date, or does neither. The
  # lock and re-check mean two runs at once can't open it twice. Dates
  # missed while the app was down or paused become one ticket, not several.
  def open_ticket!
    with_lock do
      return if !active? || on_hold? || next_on > self.class.today

      ticket = tickets.create!(
        title: title, description: description, category: category, priority: priority,
        user: client || created_by || User.admin.active.first, assignee: (assignee if assignee&.active?),
        opened_by: (created_by if client)
      )
      update_columns(next_on: next_date_after(self.class.today), updated_at: Time.current)
      ticket
    end
  end

  def next_date_after(date)
    months, days = FREQUENCIES.fetch(frequency)
    (1..).each do |n|
      candidate = (anchor_on >> (months * n)) + days * n
      return candidate if candidate > date
    end
  end

  private

  def people_are_the_right_kind
    errors.add(:client, "must be a client account") if client && !client.client?
    errors.add(:assignee, "must be active staff") if assignee && will_save_change_to_assignee_id? && !(assignee.staff? && assignee.active?)
  end
end
