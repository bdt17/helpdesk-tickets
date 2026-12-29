# Mail about the helpdesk itself rather than a ticket.
class SystemMailer < ApplicationMailer
  def test_message(user)
    mail(to: user.email, subject: "Test email from the Thomas IT Helpdesk")
  end

  def backup_failed(user, problem)
    @problem = problem
    mail(to: user.email, subject: "The helpdesk backup failed")
  end

  # SiteWatch: the other app stopped working, or works again.
  def site_problem(user, name, problem, detail)
    @name, @problem, @detail = name, problem, detail
    mail(to: user.email, subject: "#{name} #{problem}")
  end

  def site_recovered(user, name, seconds)
    @name = name
    @minutes = (seconds / 60.0).ceil
    mail(to: user.email, subject: "#{name} is working again")
  end
end
