# Replies to email that TicketsMailbox couldn't turn into a ticket. All
# are marked Auto-Submitted so well-behaved autoresponders stay quiet.
class InboundMailer < ApplicationMailer
  default "Auto-Submitted" => "auto-replied"

  def unknown_sender(email, subject)
    @subject = subject
    @email = email
    mail(to: email, subject: reply_subject(subject))
  end

  def staff_sender(user, subject)
    @subject = subject
    @email = user.email
    mail(to: user.email, subject: reply_subject(subject))
  end

  def not_created(user, subject, errors)
    @subject = subject
    @errors = errors
    @email = user.email
    mail(to: user.email, subject: reply_subject(subject))
  end

  private

  def reply_subject(subject)
    subject.present? ? "Re: #{subject}" : "About your email to Thomas IT"
  end
end
