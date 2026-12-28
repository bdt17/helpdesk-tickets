# Staff's view of a client: who they are, how to reach them, their tickets
# and time, and private notes. Accounts themselves (disabling, deleting)
# stay with admins at /admin/users.
class ClientsController < ApplicationController
  before_action :authenticate_user!
  before_action :require_staff!
  before_action :set_client, only: [ :show, :update ]

  LIMIT = 200
  RECENT_TICKETS = 15

  def index
    @query = params[:q].to_s.strip
    @clients = User.client.search_clients(@query).includes(:organization)
                   .order(Arel.sql("LOWER(COALESCE(contact_name, company_name, email))")).limit(LIMIT).to_a
    ids = @clients.map(&:id)
    @open_counts = Ticket.with_staff.where(user_id: ids).group(:user_id).count
    @last_ticket_at = Ticket.where(user_id: ids).group(:user_id).maximum(:created_at)
  end

  def show
    load_history
  end

  def update
    if @client.update(client_params)
      redirect_to client_path(@client), notice: "Saved."
    else
      load_history
      render :show, status: :unprocessable_entity
    end
  end

  private

  def set_client
    @client = User.client.find(params[:id])
  end

  def client_params
    params.require(:user).permit(:contact_name, :company_name, :phone, :staff_notes)
  end

  def load_history
    tickets = @client.tickets
    @by_status = tickets.group(:status).count
    @tickets = tickets.includes(:assignee).order(created_at: :desc).limit(RECENT_TICKETS)
    entries = TimeEntry.where(ticket: tickets)
    @minutes_total = entries.sum(:minutes)
    @minutes_this_month = entries.where(worked_on: Date.current.all_month).sum(:minutes)
    @rating = tickets.average(:satisfaction_rating)&.round(1)
    @recurring_tickets = @client.recurring_tickets.order(active: :desc, next_on: :asc)
    @teammates = @client.teammates.client.order(:email)
  end
end
