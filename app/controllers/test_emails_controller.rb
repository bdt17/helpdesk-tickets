# "Email me a test" on System health. That page can only see that SMTP is
# configured; an address the provider has blocked still looks healthy
# there, so arriving in the inbox is the real check.
class TestEmailsController < ApplicationController
  before_action :authenticate_user!
  before_action :require_admin!

  rate_limit to: 5, within: 1.hour, by: -> { current_user.id }, only: :create,
             with: -> { redirect_to reports_index_path, alert: "That's enough test emails for now. Try again in an hour." }

  # Sent right away rather than queued, so a refusal can be shown here.
  def create
    unless ActionMailer::Base.perform_deliveries
      return redirect_to(reports_index_path, alert: "Outgoing email isn't set up yet (SMTP_ADDRESS).")
    end

    SystemMailer.test_message(current_user).deliver_now
    redirect_to reports_index_path, notice: "Test sent to #{current_user.email}. If it isn't there in a few minutes, check your junk folder, then your email provider's log for a bounced or suppressed address."
  rescue Net::ProtocolError, Net::OpenTimeout, Net::ReadTimeout, OpenSSL::SSL::SSLError, SocketError, SystemCallError, IOError => e
    Rails.logger.error("Test email failed: #{e.class}: #{e.message}")
    redirect_to reports_index_path, alert: "The email provider refused the test: #{e.message.truncate(200)}"
  end
end
