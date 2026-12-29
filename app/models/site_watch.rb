require "net/http"

# Watches Network Swap from here, since a site that's down can't say so
# itself. Network Swap watches the helpdesk the same way. SiteWatchJob checks
# every 5 minutes and emails admins when something breaks, and when it's back.
class SiteWatch < ApplicationRecord
  NAME = "Network Swap"
  # Checks are 5 minutes apart, so one deploy or network blip never emails anyone.
  FAILURES_BEFORE_ALERT = 2
  TIMEOUT = 15
  DOWN = "isn't answering"
  # Plain words for the status page's names when they're false.
  PROBLEMS = {
    "database" => "the database isn't working",
    "background_jobs" => "background jobs have stopped",
    "scheduled_jobs" => "scheduled jobs have stopped",
    "no_failed_jobs" => "a background job failed",
    "file_storage" => "file storage isn't working",
    "backups" => "the latest backup failed or is late",
    "outgoing_email" => "outgoing email isn't set up",
    "payment_updates" => "payment updates from Stripe aren't set up"
  }.freeze
  # No check for this long means the result can't be trusted.
  STALE_AFTER = 20.minutes

  def self.status_url = "#{NetworkSwap.base_url}/api/health/status"

  def self.current = find_by(name: NAME)
  def self.current! = find_or_create_by!(name: NAME)

  # [ problem, detail ], both nil when all is well. The status page lists what
  # works as true or false, or "off" for something not switched on.
  def self.probe(url = status_url)
    uri = URI(url)
    response = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https", open_timeout: TIMEOUT, read_timeout: TIMEOUT) do |http|
      http.get(uri.request_uri, "User-Agent" => "ThomasIT-SiteWatch")
    end
    results = parse(response.body)
    failing = results.select { |_, ok| ok == false }.keys.sort.map { |name| PROBLEMS.fetch(name) { name.humanize.downcase } } if results
    return [ "has a problem: #{failing.to_sentence}".first(200), nil ] if failing.present?
    return [ nil, nil ] if results.present? && response.code == "200"

    [ DOWN, "It answered with code #{response.code}." ]
  rescue SystemCallError, SocketError, IOError, Timeout::Error, OpenSSL::SSL::SSLError, Net::ProtocolError, Net::HTTPBadResponse => error
    [ DOWN, "#{error.class}: #{error.message}".first(200) ]
  end

  def self.parse(body)
    results = JSON.parse(body.to_s)
    results if results.is_a?(Hash)
  rescue JSON::ParserError
    nil
  end
  private_class_method :parse

  # Saves one result. Returns :problem or :recovered when it's time to email.
  def record!(problem, detail, now: Time.current)
    with_lock do
      event = problem ? failed(problem, now) : worked
      update!(problem: problem, detail: detail, checked_at: now)
      event
    end
  end

  def fresh?(now: Time.current) = checked_at.present? && checked_at > now - STALE_AFTER
  def healthy? = fresh? && problem.nil?

  private

  def failed(new_problem, now)
    seen_twice = problem == new_problem
    self.failures += 1
    self.down_since ||= now
    return if new_problem == alerted_problem || failures < FAILURES_BEFORE_ALERT
    # Already told about something else: only say more once it's settled.
    return if alerted_problem && !seen_twice

    self.alerted_problem = new_problem
    :problem
  end

  def worked
    event = :recovered if alerted_problem
    assign_attributes(failures: 0, alerted_problem: nil, down_since: nil)
    event
  end
end
