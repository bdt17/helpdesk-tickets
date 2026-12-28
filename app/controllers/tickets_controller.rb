class TicketsController < ApplicationController
  before_action :authenticate_user!
  before_action :set_ticket, only: [ :show, :edit, :update, :destroy, :rate ]

  def index
    @tickets = filtered_tickets(policy_scope(Ticket)).includes(:assignee, user: :organization).order(created_at: :desc)
    @ticket = Ticket.new
  end

  def show
    authorize @ticket
    @comments = current_user.agent? || current_user.admin? ? @ticket.comments : @ticket.comments.where(internal: false)
    @comments = @comments.includes(:user).order(created_at: :asc)
    @comment = @ticket.comments.build
    if current_user.agent? || current_user.admin?
      @time_entries = @ticket.time_entries.includes(:user).order(:created_at)
      @saved_replies = SavedReply.order(:title).to_a
    end
  end

  def new
    @ticket = Ticket.new(TicketTemplate.attributes_for(params[:template], current_user))
    @template = TicketTemplate.find(params[:template])
    authorize @ticket
    # "Open a ticket for them" on a client's page.
    @client_email = User.client.active.find_by(id: params[:client_id])&.email if current_user.staff? && params[:client_id].present?
    return unless current_user.ticket_limit_reached?

    redirect_to billing_path, alert: ticket_limit_message
  end

  def create
    requester = ticket_requester
    @ticket = Ticket.new(ticket_params.merge(user: requester))
    @ticket.opened_by = current_user if requester != current_user
    authorize @ticket

    if (problem = requester_problem(requester))
      @ticket.errors.add(:base, problem)
      render :new, status: :unprocessable_entity
    elsif @ticket.save # also saves a brand-new client, or neither
      TicketNotifier.ticket_created(@ticket, current_user)
      redirect_to ticket_path(@ticket), notice: ticket_created_notice(@ticket)
    else
      render :new, status: :unprocessable_entity
    end
  end

  def edit
    authorize @ticket
  end

  def update
    authorize @ticket
    was_open = !(@ticket.resolved? || @ticket.closed?)
    previous_assignee_id = @ticket.assignee_id
    # Attached separately from the rest of ticket_params, and always via
    # .attach (append), never mass-assignment (which would replace every
    # existing attachment) - see attach_uploaded_files. Short-circuits
    # before touching the rest of ticket_params if the attachment itself
    # was rejected, so nothing about a bad upload gets a false "Updated!".
    if attach_uploaded_files(@ticket) && @ticket.update(ticket_params.except(:attachments))
      notify_resolution(@ticket) if was_open && (@ticket.resolved? || @ticket.closed?)
      TicketNotifier.ticket_assigned(@ticket, current_user) if @ticket.assignee_id != previous_assignee_id
      redirect_to tickets_path, notice: "Updated!"
    else
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    authorize @ticket
    @ticket.destroy
    redirect_to tickets_path, notice: "Deleted!"
  end

  # Staff: set the status and/or assignee of several tickets at once from
  # the ticket list. Each ticket is updated on its own, so the usual
  # resolved/assigned emails still go out.
  def bulk_update
    authorize Ticket, :index?
    return redirect_back_or_to(tickets_path, alert: "Only staff can do that.") unless current_user.staff?

    attrs = {}
    attrs[:status] = params[:status] if Ticket.statuses.key?(params[:status].to_s)
    if params[:assignee_id] == "none"
      attrs[:assignee_id] = nil
    elsif params[:assignee_id].present?
      assignee = User.staff.active.find_by(id: params[:assignee_id])
      attrs[:assignee_id] = assignee.id if assignee
    end
    tickets = policy_scope(Ticket).where(id: Array(params[:ticket_ids]))
    return redirect_back_or_to(tickets_path, alert: "Pick some tickets and a change to make.") if attrs.empty? || tickets.none?

    updated = tickets.includes(:user, :assignee).count do |ticket|
      was_open = !(ticket.resolved? || ticket.closed?)
      previous_assignee_id = ticket.assignee_id
      next false unless ticket.update(attrs)

      notify_resolution(ticket) if was_open && (ticket.resolved? || ticket.closed?)
      TicketNotifier.ticket_assigned(ticket, current_user) if ticket.assignee_id && ticket.assignee_id != previous_assignee_id
      true
    end
    redirect_back_or_to tickets_path, notice: "Updated #{helpers.pluralize(updated, 'ticket')}."
  end

  def rate
    authorize @ticket, :rate?
    if @ticket.update(satisfaction_params)
      notice = if @ticket.satisfaction_rating == 5 && ENV["GOOGLE_REVIEW_URL"].present?
        "Thanks! If you have a moment, a Google review really helps us."
      else
        "Thanks for the feedback!"
      end
      redirect_to ticket_path(@ticket), notice: notice
    else
      redirect_to ticket_path(@ticket), alert: @ticket.errors.full_messages.to_sentence
    end
  end

  private

  # Staff can log a ticket for a client who phoned; everyone else files
  # their own, whatever the form says.
  def ticket_requester
    email = params[:client_email].to_s.strip.downcase
    return current_user if !current_user.staff? || email.blank? || email == current_user.email

    requester = User.find_or_build_client(email)
    requester.invitation_pending = true if requester.new_record?
    requester
  end

  def requester_problem(requester)
    return if requester == current_user
    return "#{requester.email} is a staff account. Leave the client email blank for your own tickets." if requester.staff?
    return "#{requester.email} is disabled. Enable the account on the Users page first." unless requester.active?

    "Client #{requester.errors.full_messages.to_sentence.downcase_first}." if requester.new_record? && requester.invalid?
  end

  # has_many_attached's normal writer (mass-assignment via ticket_params)
  # REPLACES the whole attachment set, which is exactly right for #create
  # (a brand-new ticket has nothing to replace) but wrong for #update -
  # uploading one more screenshot would silently delete every earlier one.
  # .attach always appends instead, regardless of how many are already there.
  #
  # Returns whether the attach actually succeeded. For an already-persisted,
  # otherwise-unchanged record (always true for @ticket at this point in
  # #update - this runs before ticket_params touches anything else),
  # Attached::Many#attach calls record.save internally, which runs this
  # model's own validations (including attachments_are_valid) before
  # anything is written - an invalid file (wrong type, too big, too many)
  # is never persisted at all, it just leaves ticket.errors populated and
  # returns without raising. Checking that here is what stops a rejected
  # upload from silently vanishing behind a false "Updated!".
  def attach_uploaded_files(ticket)
    files = Array(params.dig(:ticket, :attachments)).reject(&:blank?)
    return true if files.empty?

    ticket.attachments.attach(files)
    ticket.errors.empty?
  end

  # Filters are applied on top of policy_scope, never instead of it - a
  # client filtering by status still only ever sees their own
  # organization's tickets, since `scope` here is already the
  # authorized set.
  def filtered_tickets(scope)
    # "unresolved" (open + in progress) and assignee "none" back the
    # dashboard's clickable stats; they aren't real column values.
    if params[:status] == "unresolved"
      # Staff's to-do list leaves out tickets waiting on the client.
      scope = current_user.staff? ? scope.with_staff : scope.unresolved
    elsif params[:status].present?
      scope = scope.where(status: params[:status])
    end
    scope = scope.where(user_id: params[:client_id]) if params[:client_id].present? && current_user.staff?
    scope = scope.where(priority: params[:priority]) if params[:priority].present?
    scope = scope.where(category: params[:category]) if params[:category].present?
    if params[:assignee_id] == "none"
      scope = scope.where(assignee_id: nil)
    elsif params[:assignee_id].present?
      scope = scope.where(assignee_id: params[:assignee_id])
    end

    if params[:q].present?
      # LOWER(...) LIKE rather than ILIKE/case-insensitive collation
      # tricks, since this app runs SQLite in dev/test and PostgreSQL in
      # production and this is the one pattern that behaves the same on
      # both.
      term = "%#{params[:q].downcase}%"
      # "123", "#123" or "swap 123" also finds the ticket linked to
      # Network Swap ticket 123.
      swap_number = params[:q].strip[/\A(?:swap\s*)?#?\s*(\d+)\z/i, 1]
      scope = scope.where("LOWER(title) LIKE :term OR LOWER(description) LIKE :term OR swap_ticket_number = :swap",
                          term: term, swap: swap_number.to_s)
    end

    scope
  end

  def ticket_limit_message
    extra = Plan.extra_tickets_enabled? ? " or buy extra tickets" : ""
    if current_user.subscribed?
      "Your #{current_user.plan_definition&.name} plan includes #{current_user.monthly_ticket_limit} tickets a month and you've used them all - upgrade#{extra} to keep filing this month."
    else
      "You've used your free ticket#{'s' unless Plan.free_tickets_per_month == 1} for this month. Pick a plan#{extra} to keep getting support."
    end
  end

  def notify_resolution(ticket)
    return if ticket.user.nil? || ticket.user == current_user

    TicketMailer.resolved(ticket, ticket.user).deliver_later
  end

  def set_ticket
    # :rate is routed as a nested /tickets/:ticket_id/satisfaction, so its
    # id param comes in as :ticket_id rather than :id.
    @ticket = Ticket.find(params[:id] || params[:ticket_id])
  end

  def ticket_params
    permitted = params.require(:ticket).permit(:title, :description, :category, :swap_ticket_number, attachments: [])
    if current_user.staff?
      permitted.merge!(params.require(:ticket).permit(:status, :priority, :assignee_id))
    elsif action_name == "create"
      # Whoever files a ticket says how urgent it is - otherwise every
      # client ticket defaulted to medium (3-day SLA), even "server down",
      # and a Priority-plan client could never get the 4-hour response they
      # pay for. Ticket#priority_allowed_by_plan still caps it by plan.
      # Only on create: after that, staff own the priority.
      permitted.merge!(params.require(:ticket).permit(:priority))
    end
    permitted
  end

  def ticket_created_notice(ticket)
    if ticket.opened_by
      extra = ticket.user.invitation_pending? ? " with a link to set their password" : ""
      return "Ticket ##{ticket.id} opened for #{ticket.user.email}. We've emailed them#{extra}."
    end
    return "Ticket created." if current_user.staff?

    window = Ticket::SLA_WINDOWS.fetch(ticket.priority.to_sym).inspect
    notice = "Ticket ##{ticket.id} received. We aim to respond within #{window} - you'll get an email when we reply."
    notice += " We're closed right now, so we'll start on it from #{BusinessHours.next_opening_phrase}." unless BusinessHours.open?
    notice
  end

  def satisfaction_params
    params.require(:ticket).permit(:satisfaction_rating, :satisfaction_comment)
  end
end
