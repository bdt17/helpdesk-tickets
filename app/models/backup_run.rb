# One backup attempt. finished_at is only set once the uploaded copy has
# been downloaded again, opened and checked.
class BackupRun < ApplicationRecord
  # Still open after this long means it was cut off, e.g. by a restart.
  STALLED_AFTER = 30.minutes

  scope :succeeded, -> { where.not(finished_at: nil).where(error: nil) }
  scope :in_progress, -> { where(finished_at: nil, error: nil, created_at: STALLED_AFTER.ago..) }

  def stalled?
    finished_at.nil? && error.nil? && created_at < STALLED_AFTER.ago
  end
end
