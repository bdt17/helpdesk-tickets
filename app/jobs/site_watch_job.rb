# Every 5 minutes (config/recurring.yml): is Network Swap up and healthy?
class SiteWatchJob < ApplicationJob
  queue_as :default

  def perform
    problem, detail = SiteWatch.probe
    watch = SiteWatch.current!
    since = watch.down_since
    case watch.record!(problem, detail)
    when :problem then admins { |admin| SystemMailer.site_problem(admin, SiteWatch::NAME, problem, detail) }
    when :recovered then admins { |admin| SystemMailer.site_recovered(admin, SiteWatch::NAME, (Time.current - since).round) }
    end
  end

  private

  def admins
    User.admin.active.find_each { |admin| yield(admin).deliver_later }
  end
end
