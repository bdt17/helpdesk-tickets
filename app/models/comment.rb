class Comment < ApplicationRecord
  belongs_to :ticket
  belongs_to :user

  validates :body, presence: true

  after_create_commit :track_awaiting_reply

  private

  # The requester's side spoke last -> waiting on staff (see
  # UnansweredReplyNudgeJob); a public staff comment answers it. Internal
  # notes don't count as an answer.
  def track_awaiting_reply
    if user&.staff?
      ticket.update_columns(awaiting_reply_since: nil) unless internal?
    elsif ticket.awaiting_reply_since.nil?
      ticket.update_columns(awaiting_reply_since: created_at)
    end
  end
end
