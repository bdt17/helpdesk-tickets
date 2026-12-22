require "net/http"

# Copies a new contact-form lead into the Network Swap app's Leads list
# (its POST /api/helpdesk/leads), so every lead is in one place. Off until
# NETWORK_SWAP_API_TOKEN is set - the same value as HELPDESK_API_TOKEN on
# the Network Swap app.
class LeadForwardJob < ApplicationJob
  queue_as :default

  class ForwardError < StandardError; end

  retry_on ForwardError, Net::OpenTimeout, Net::ReadTimeout, SocketError, Errno::ECONNREFUSED,
           wait: :polynomially_longer, attempts: 5

  def self.configured?
    ENV["NETWORK_SWAP_API_TOKEN"].present?
  end

  def perform(lead)
    return unless self.class.configured?
    return if lead.swap_lead_id.present?

    uri = URI("#{NetworkSwap.base_url}/api/helpdesk/leads")
    request = Net::HTTP::Post.new(uri, "Content-Type" => "application/json", "Authorization" => "Bearer #{ENV['NETWORK_SWAP_API_TOKEN']}")
    request.body = { lead: lead.slice(:name, :company, :email, :phone, :message) }.to_json
    response = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https", open_timeout: 10, read_timeout: 15) { |http| http.request(request) }

    case response
    when Net::HTTPCreated
      lead.update_column(:swap_lead_id, JSON.parse(response.body)["id"])
    when Net::HTTPUnprocessableEntity, Net::HTTPUnauthorized
      # Retrying won't help: bad data, or the two tokens don't match.
      Rails.logger.error("LeadForwardJob: lead #{lead.id} refused (#{response.code}): #{response.body.to_s.first(300)}")
    else
      raise ForwardError, "HTTP #{response.code}"
    end
  end
end
