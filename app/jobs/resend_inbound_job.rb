require "net/http"

# Downloads an email Resend received for us and hands it to Action Mailbox
# (TicketsMailbox). Action Mailbox ignores a message it already has, so a
# repeated webhook or a retry can't open the same ticket twice.
class ResendInboundJob < ApplicationJob
  queue_as :default

  class FetchError < StandardError; end

  # SystemCallError covers both dropped connections and storage that can't
  # be written to. Eight tries stretch over about an hour.
  retry_on FetchError, Net::OpenTimeout, Net::ReadTimeout, SocketError, SystemCallError,
           wait: :polynomially_longer, attempts: 8

  def perform(email_id)
    details = JSON.parse(get("https://api.resend.com/emails/receiving/#{ERB::Util.url_encode(email_id)}",
                             "Authorization" => "Bearer #{ENV['RESEND_INBOUND_API_KEY']}"))
    # A short-lived signed link, so the API key isn't sent to it.
    download_url = details.dig("raw", "download_url") or raise FetchError, "no raw email for #{email_id}"
    ActionMailbox::InboundEmail.create_and_extract_message_id!(get(download_url))
  end

  private

  def get(url, headers = {})
    uri = URI(url)
    raise FetchError, "refusing a non-HTTPS link" unless uri.scheme == "https"

    request = Net::HTTP::Get.new(uri, headers)
    response = Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 10, read_timeout: 30) { |http| http.request(request) }
    raise FetchError, "HTTP #{response.code} from #{uri.host}" unless response.is_a?(Net::HTTPSuccess)

    response.body
  end
end
