# Staff set up tickets that open themselves on a schedule.
class RecurringTicketsController < ApplicationController
  before_action :authenticate_user!
  before_action :require_staff!
  before_action :set_recurring_ticket, only: [ :edit, :update, :destroy ]

  def index
    load_list
    @recurring_ticket = RecurringTicket.new(client: User.client.find_by(id: params[:client_id]), next_on: RecurringTicket.today)
  end

  def create
    @recurring_ticket = RecurringTicket.new(recurring_ticket_params.merge(created_by: current_user))
    if @recurring_ticket.save
      redirect_to recurring_tickets_path, notice: "Set up. The first ticket opens on #{l(@recurring_ticket.next_on, format: :long)}."
    else
      load_list
      render :index, status: :unprocessable_entity
    end
  end

  def edit
  end

  def update
    if @recurring_ticket.update(recurring_ticket_params)
      redirect_to recurring_tickets_path, notice: "Repeating ticket updated."
    else
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    @recurring_ticket.destroy!
    redirect_to recurring_tickets_path, notice: "Deleted. Tickets it already opened are still there."
  end

  private

  def load_list
    @recurring_tickets = RecurringTicket.includes(:assignee, client: :organization).order(active: :desc, next_on: :asc)
  end

  def set_recurring_ticket
    @recurring_ticket = RecurringTicket.find(params[:id])
  end

  def recurring_ticket_params
    params.require(:recurring_ticket).permit(:title, :description, :category, :priority, :frequency, :next_on, :client_id, :assignee_id, :active)
  end
end
