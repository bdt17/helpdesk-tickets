module Webhooks
  # Resend's "email.received" webhook, for email-to-ticket. It carries only
  # metadata, so ResendInboundJob fetches the message itself.
  class ResendController < ActionController::API
    TOLERANCE = 5.minutes

    def create
      return head :not_found unless EmailToTicket.ingress == :resend
      return head :unauthorized unless verified?

      event = JSON.parse(request.raw_post)
      email_id = event.dig("data", "email_id")
      ResendInboundJob.perform_later(email_id) if event["type"] == "email.received" && email_id.present?
      head :ok
    rescue JSON::ParserError
      head :bad_request
    end

    private

    # Svix signatures: HMAC-SHA256 of "id.timestamp.body", keyed with the
    # base64 part of the "whsec_..." secret. The header can list several
    # signatures ("v1,abc v1,def") while a secret is being rotated.
    def verified?
      secret = ENV["RESEND_WEBHOOK_SECRET"].to_s.strip
      id, timestamp = request.headers["svix-id"], request.headers["svix-timestamp"]
      return false if secret.blank? || id.blank? || (timestamp.to_i - Time.current.to_i).abs > TOLERANCE

      key = Base64.decode64(secret.delete_prefix("whsec_"))
      expected = Base64.strict_encode64(OpenSSL::HMAC.digest("SHA256", key, "#{id}.#{timestamp}.#{request.raw_post}"))
      request.headers["svix-signature"].to_s.split.any? do |signature|
        version, value = signature.split(",", 2)
        version == "v1" && ActiveSupport::SecurityUtils.secure_compare(value.to_s, expected)
      end
    end
  end
end
