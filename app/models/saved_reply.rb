# A canned answer staff can drop into a ticket comment (see the "Insert a
# saved reply" picker on the ticket page). Shared by all staff.
class SavedReply < ApplicationRecord
  validates :title, presence: true, length: { maximum: 100 }
  validates :body, presence: true, length: { maximum: 5_000 }
end
