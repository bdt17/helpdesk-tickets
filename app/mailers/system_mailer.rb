# Mail about the helpdesk itself rather than a ticket.
class SystemMailer < ApplicationMailer
  def test_message(user)
    mail(to: user.email, subject: "Test email from the Thomas IT Helpdesk")
  end
end
