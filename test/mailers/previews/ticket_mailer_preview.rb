# Development only: open http://localhost:3000/rails/mailers to see these.
# Uses whatever tickets/comments are in the local database.
class TicketMailerPreview < ActionMailer::Preview
  def received
    TicketMailer.received(Ticket.first!)
  end

  def comment_posted
    comment = Comment.where(internal: false).first!
    TicketMailer.comment_posted(comment, comment.ticket.user)
  end

  def resolved
    ticket = Ticket.first!
    TicketMailer.resolved(ticket, ticket.user)
  end
end
