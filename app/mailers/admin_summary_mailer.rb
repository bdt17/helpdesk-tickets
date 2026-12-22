# Monday-morning summary for admins (see WeeklySummaryJob).
class AdminSummaryMailer < ApplicationMailer
  def weekly(admin, stats)
    @stats = stats
    @admin = admin
    mail(to: admin.email, subject: "Your week at Thomas IT: #{stats[:new_tickets]} new #{'ticket'.pluralize(stats[:new_tickets])}, #{stats[:lead_count]} new #{'lead'.pluralize(stats[:lead_count])}")
  end
end
