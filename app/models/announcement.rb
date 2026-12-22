# A message staff post for every signed-in user, e.g. "Microsoft 365 is
# down; we're on it" - shown as a banner on every page until it's ended or
# expires, so clients don't each file the same ticket.
class Announcement < ApplicationRecord
  LEVELS = { "info" => "Information", "warning" => "Warning", "danger" => "Outage" }.freeze

  belongs_to :created_by, class_name: "User", optional: true

  validates :message, presence: true, length: { maximum: 500 }
  validates :level, inclusion: { in: LEVELS.keys }

  scope :current, -> { where(active: true).where("expires_at IS NULL OR expires_at > ?", Time.current).order(created_at: :desc) }

  def current?
    active? && (expires_at.nil? || expires_at.future?)
  end
end
