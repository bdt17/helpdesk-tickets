# When someone is at the desk. Configured in Render:
#   BUSINESS_HOURS      "mon-fri 08:00-17:00" (default)
#   BUSINESS_TIME_ZONE  a Rails zone name, default "Arizona"
#   EMERGENCY_PHONE     optional, shown in the after-hours notice
# Used for the after-hours notice clients see and to keep reply nudges
# (UnansweredReplyNudgeJob) inside working hours.
module BusinessHours
  DAYS = %w[sun mon tue wed thu fri sat].freeze
  DEFAULT = "mon-fri 08:00-17:00".freeze
  FORMAT = /\A(sun|mon|tue|wed|thu|fri|sat)-(sun|mon|tue|wed|thu|fri|sat)\s+(\d{1,2}):(\d{2})-(\d{1,2}):(\d{2})\z/

  def self.time_zone
    ActiveSupport::TimeZone[ENV.fetch("BUSINESS_TIME_ZONE", "Arizona")] || ActiveSupport::TimeZone["Arizona"]
  end

  def self.schedule
    match = ENV.fetch("BUSINESS_HOURS", DEFAULT).to_s.strip.downcase.match(FORMAT) || DEFAULT.match(FORMAT)
    first, last = DAYS.index(match[1]), DAYS.index(match[2])
    days = first <= last ? (first..last).to_a : (first..6).to_a + (0..last).to_a
    { days: days, opens: match[3].to_i * 60 + match[4].to_i, closes: match[5].to_i * 60 + match[6].to_i }
  end

  def self.open?(at = Time.current)
    local = at.in_time_zone(time_zone)
    minutes = local.hour * 60 + local.min
    schedule[:days].include?(local.wday) && minutes >= schedule[:opens] && minutes < schedule[:closes]
  end

  # The next moment the desk opens (now, if it's open).
  def self.next_opening(at = Time.current)
    return at if open?(at)

    local = at.in_time_zone(time_zone)
    8.times do |offset|
      day = local.to_date + offset
      next unless schedule[:days].include?(day.wday)

      opening = time_zone.local(day.year, day.month, day.day) + schedule[:opens].minutes
      return opening if opening > local
    end
    nil
  end

  def self.emergency_phone
    ENV["EMERGENCY_PHONE"].presence
  end

  # "Mon–Fri, 8:00am–5:00pm (Arizona time)"
  def self.description
    s = schedule
    days = s[:days].size == 7 ? "Every day" : "#{DAYS[s[:days].first].capitalize}–#{DAYS[s[:days].last].capitalize}"
    "#{days}, #{clock(s[:opens])}–#{clock(s[:closes])} (#{time_zone.name} time)"
  end

  # "8:00am Monday", "8:00am tomorrow"
  def self.next_opening_phrase(at = Time.current)
    opening = next_opening(at) or return "our next business day"
    local_now = at.in_time_zone(time_zone)
    day = case (opening.to_date - local_now.to_date).to_i
    when 0 then "today"
    when 1 then "tomorrow"
    else opening.strftime("%A")
    end
    "#{opening.strftime('%-l:%M%P')} #{day}"
  end

  def self.clock(minutes)
    Time.utc(2000, 1, 1).advance(minutes: minutes).strftime("%-l:%M%P")
  end
  private_class_method :clock
end
