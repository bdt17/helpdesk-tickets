# Where the Network Swap app (Thomas IT's staff/billing system) lives, for
# links and the lead hand-off. NETWORK_SWAP_URL overrides the default.
module NetworkSwap
  def self.base_url
    ENV.fetch("NETWORK_SWAP_URL", "https://network-swap-app.onrender.com").chomp("/")
  end

  # The support plans we sell: prices, hours included and how fast urgent
  # work starts. Those promises live there, not on this free portal.
  def self.pricing_url = "#{base_url}/pricing"

  def self.ticket_url(number)
    "#{base_url}/swaps/#{ERB::Util.url_encode(number)}"
  end

  # Its New quote page, prefilled from a helpdesk ticket.
  def self.new_quote_url(ticket, ticket_url:)
    "#{base_url}/quotes/new?" + { title: ticket.title.to_s.first(150), scope: "From helpdesk ticket ##{ticket.id}: #{ticket_url}" }.to_query
  end
end
