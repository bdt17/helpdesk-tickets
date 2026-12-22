# Development only: http://localhost:3000/rails/mailers/admin_summary_mailer/weekly
class AdminSummaryMailerPreview < ActionMailer::Preview
  def weekly
    AdminSummaryMailer.weekly(User.admin.first!, WeeklySummary.new.stats)
  end
end
