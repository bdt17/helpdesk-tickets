# On hardware and network tickets the client can ask for a quote for
# replacement equipment (Ticket#quote_offer?). Staff see a "Quote
# requested" tag, build the quote in the Network Swap app, then mark it
# sent here.
class QuoteRequestsController < ApplicationController
  before_action :authenticate_user!
  before_action :set_ticket

  def create
    authorize @ticket, :show?
    return redirect_to ticket_path(@ticket) if current_user.staff? || !@ticket.quote_offer?

    @ticket.update!(quote_requested_at: Time.current)
    comment = @ticket.comments.create!(user: current_user, body: "I'd like a quote for replacement equipment, please.")
    TicketNotifier.comment_posted(comment, current_user)
    redirect_to ticket_path(@ticket), notice: "Got it - we'll put together a quote and send it to you."
  end

  # Staff: the quote has been sent.
  def destroy
    authorize @ticket, :show?
    return redirect_to ticket_path(@ticket) unless current_user.staff?

    @ticket.update!(quote_sent_at: Time.current)
    @ticket.comments.create!(user: current_user, body: "Replacement quote sent.", internal: true)
    redirect_to ticket_path(@ticket), notice: "Marked the quote as sent."
  end

  private

  def set_ticket
    @ticket = Ticket.find(params[:ticket_id])
  end
end
