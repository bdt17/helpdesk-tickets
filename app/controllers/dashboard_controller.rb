class DashboardController < ApplicationController
  before_action :authenticate_user!

  def index
    @scope = policy_scope(Ticket)
    @total = @scope.count
    @by_status = @scope.group(:status).count
    # Tickets waiting on the client aren't on staff's to-do list, but a
    # client still counts them as open.
    open_tickets = current_user.staff? ? @scope.with_staff : @scope.unresolved
    @by_priority = open_tickets.group(:priority).count
    @open_count = open_tickets.count
    @waiting_count = @by_status["waiting"] || 0
    @overdue = @scope.overdue.order(:due_at)
    @recent = @scope.includes(:user).order(created_at: :desc).limit(10)

    if current_user.agent? || current_user.admin?
      @unassigned_count = open_tickets.where(assignee_id: nil).count
      # Critical first, then high; oldest deadline first within each.
      @urgent = open_tickets.where(priority: [ :critical, :high ])
        .includes(:assignee, user: :organization)
        .order(Arel.sql("CASE priority WHEN 'critical' THEN 0 ELSE 1 END"), :due_at)
        .limit(20)
    end
  end
end
