# Mondays (config/recurring.yml): emails every active admin last week's
# summary (WeeklySummary).
class WeeklySummaryJob < ApplicationJob
  queue_as :default

  def perform
    stats = WeeklySummary.new.stats
    User.admin.active.find_each do |admin|
      AdminSummaryMailer.weekly(admin, stats).deliver_later
    end
  end
end
