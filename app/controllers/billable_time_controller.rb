require "csv"

# Admin report of billable technician time per client for one month, to
# invoice from (in the Network Swap app). Downloadable as CSV.
class BillableTimeController < ApplicationController
  before_action :authenticate_user!
  before_action :require_admin!

  # How a client is named in money reports: their organization if they
  # have one, otherwise their email.
  def self.client_label(user)
    return "Unknown requester" unless user

    user.organization&.name.presence || user.email
  end

  def index
    @month = parse_month(params[:month])
    @rate = TimeEntry.hourly_rate
    entries = TimeEntry.billable.where(worked_on: @month.all_month)
                       .includes(:user, ticket: { user: :organization }).order(:worked_on, :id).to_a
    @groups = entries.group_by { |entry| self.class.client_label(entry.ticket.user) }.sort_by { |name, _| name.downcase }
    @total_minutes = entries.sum(&:minutes)

    respond_to do |format|
      format.html
      format.csv { send_data to_csv(entries), filename: "billable-time-#{@month.strftime('%Y-%m')}.csv", type: "text/csv" }
    end
  end

  private

  def parse_month(value)
    Date.strptime(value.to_s, "%Y-%m").beginning_of_month
  rescue Date::Error
    Date.current.beginning_of_month
  end

  def to_csv(entries)
    CSV.generate do |csv|
      csv << [ "Client", "Date", "Helpdesk ticket", "Network Swap ticket", "Ticket title", "Technician", "Minutes", "Hours", ("Amount" if @rate), "Note" ].compact
      entries.each do |entry|
        hours = (entry.minutes / 60.0).round(2)
        csv << [
          self.class.client_label(entry.ticket.user), entry.worked_on.iso8601, "##{entry.ticket_id}",
          entry.ticket.swap_ticket_number.presence && "##{entry.ticket.swap_ticket_number}",
          entry.ticket.title, entry.user.email, entry.minutes, hours,
          (format("%.2f", hours * @rate) if @rate), entry.note
        ].then { |row| @rate ? row : row.values_at(0..7, 9) }.map { |cell| csv_safe(cell) }
      end
    end
  end

  # Spreadsheet apps run cells starting with these as formulas.
  def csv_safe(value)
    value.is_a?(String) && value.start_with?("=", "+", "-", "@") ? "'#{value}" : value
  end
end
