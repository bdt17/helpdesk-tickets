# Mail about the helpdesk itself rather than a ticket.
class SystemMailer < ApplicationMailer
  def test_message(user)
    mail(to: user.email, subject: "Test email from the Thomas IT Helpdesk")
  end

  def backup_failed(user, problem)
    @problem = problem
    mail(to: user.email, subject: "The helpdesk backup failed")
  end
end
