# Email-to-ticket: clients email support@ (MAIL_FROM) and it becomes a
# ticket, or a comment when they reply to one of our ticket emails.
# Turned on in Render by setting ACTION_MAILBOX_INGRESS to the inbound
# provider that posts mail to us (see TicketsMailbox, docs/EMAIL_TO_TICKET.md).
# Resend goes through Webhooks::ResendController; Rails handles the others.
module EmailToTicket
  INGRESSES = %w[resend postmark mailgun sendgrid mandrill relay].freeze

  def self.ingress
    value = ENV["ACTION_MAILBOX_INGRESS"].to_s.strip.downcase
    value.to_sym if INGRESSES.include?(value)
  end

  def self.enabled?
    ingress.present?
  end

  def self.address
    ApplicationMailer.default[:from]
  end
end
