class TicketMailer < ApplicationMailer
  # To staff: a ticket just came in.
  def new_ticket(ticket, recipient)
    @ticket = ticket
    @recipient = recipient

    prefix = ticket.critical? || ticket.high? ? "[#{ticket.priority.upcase}] " : ""
    mail(to: recipient.email, subject: "#{prefix}New ticket ##{ticket.id} #{ticket.title}")
  end

  # To the person who filed it: we've got it, here's when to expect a reply.
  def received(ticket)
    @ticket = ticket
    @recipient = ticket.user
    @response_window = Ticket::SLA_WINDOWS.fetch(ticket.priority.to_sym).inspect

    mail(to: @recipient.email, subject: "We received your ticket ##{ticket.id} #{ticket.title}")
  end

  # To a client whose ticket staff logged for them (they phoned, say).
  # set_password_token is only there for clients with no password yet.
  def logged_for_client(ticket, set_password_token = nil)
    @ticket = ticket
    @recipient = ticket.user
    @response_window = Ticket::SLA_WINDOWS.fetch(ticket.priority.to_sym).inspect
    if set_password_token
      @set_password_url = edit_user_password_url(reset_password_token: set_password_token, invite: 1)
      @valid_for = User::INVITE_LINK_VALIDITY.inspect
    end

    mail(to: @recipient.email, subject: "We opened ticket ##{ticket.id} for you: #{ticket.title}")
  end

  # To a staff member someone else just assigned the ticket to.
  def assigned(ticket, recipient, assigner)
    @ticket = ticket
    @recipient = recipient
    @assigner = assigner

    prefix = ticket.critical? || ticket.high? ? "[#{ticket.priority.upcase}] " : ""
    mail(to: recipient.email, subject: "#{prefix}Assigned to you: ##{ticket.id} #{ticket.title}")
  end

  def comment_posted(comment, recipient)
    @comment = comment
    @ticket = comment.ticket
    @recipient = recipient

    mail(to: recipient.email, subject: "New comment on ##{@ticket.id} #{@ticket.title}")
  end

  def escalated(ticket, recipient)
    @ticket = ticket
    @recipient = recipient

    mail(to: recipient.email, subject: "⚠️ Escalated: ##{@ticket.id} #{@ticket.title}")
  end

  def reply_waiting(ticket, recipient)
    @ticket = ticket
    @recipient = recipient
    @waiting = ticket.awaiting_reply_since
    mail(to: recipient.email, subject: "⏰ Client is waiting for a reply: ##{ticket.id} #{ticket.title}")
  end

  # To the client: we asked something and haven't heard back.
  def answer_needed(ticket)
    @ticket = ticket
    @recipient = ticket.user
    @question = ticket.comments.where(internal: false).order(:created_at).last

    mail(to: @recipient.email, subject: "Reminder: we need your answer on ##{ticket.id} #{ticket.title}")
  end

  # To staff: the client never answered, so it's back on the to-do list.
  def no_answer(ticket, recipient, days)
    @ticket = ticket
    @recipient = recipient
    @days = days

    mail(to: recipient.email, subject: "No answer from the client: ##{ticket.id} #{ticket.title}")
  end

  def resolved(ticket, recipient)
    @ticket = ticket
    @recipient = recipient

    mail(to: recipient.email, subject: "Resolved: ##{@ticket.id} #{@ticket.title}")
  end
end
