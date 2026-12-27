# Parsing of local dates and times (DESIGN.md 7.1). Input is interpreted in
# Europe/Bratislava and turned into a UTC instant. Nothing is ever shifted
# silently: a non-existent or ambiguous local time is rejected.
module TimeInput
  # Carries one of the error keys invalid_date, invalid_time, nonexistent_time, ambiguous_time.
  class Error < StandardError
    attr_reader :key

    def initialize(key)
      @key = key
      super(key.to_s)
    end
  end

  DATE_FORMAT = /\A\d{4}-\d{2}-\d{2}\z/
  TIME_FORMAT = /\A([01]\d|2[0-3]):([0-5]\d)\z/

  module_function

  def zone = Time.find_zone!("Europe/Bratislava")

  # Local date from "YYYY-MM-DD"; raises Error(:invalid_date).
  def parse_date(value)
    raise Error, :invalid_date unless value.is_a?(String) && DATE_FORMAT.match?(value)

    Date.iso8601(value)
  rescue Date::Error
    raise Error, :invalid_date
  end

  # The same, but nil for an invalid value (query parameters fall back to a default).
  def date_or_nil(value)
    parse_date(value)
  rescue Error
    nil
  end

  # UTC instant (ActiveSupport::TimeWithZone in Europe/Bratislava) of a local date and "HH:MM".
  def parse(date:, time:)
    day = date.is_a?(Date) ? date : parse_date(date)
    match = time.is_a?(String) ? TIME_FORMAT.match(time) : nil
    raise Error, :invalid_time unless match

    wall = Time.utc(day.year, day.month, day.day, match[1].to_i, match[2].to_i)
    periods = zone.tzinfo.periods_for_local(wall)
    raise Error, :nonexistent_time if periods.empty?
    raise Error, :ambiguous_time if periods.size > 1

    zone.tzinfo.local_to_utc(wall, periods.first).then { |utc| utc.in_time_zone(zone) }
  end

  # Half-hour rule: the local minute is 00 or 30 and the seconds are zero.
  def half_hour?(instant)
    local = instant.in_time_zone(zone)
    [ 0, 30 ].include?(local.min) && local.sec.zero? && local.subsec.zero?
  end

  # True when the local wall-clock time of the instant is neither non-existent nor
  # ambiguous, so it can be booked by date and start time (DESIGN.md 7.2).
  def unambiguous_local?(instant)
    local = instant.in_time_zone(zone)
    wall = Time.utc(local.year, local.month, local.day, local.hour, local.min, local.sec)
    zone.tzinfo.periods_for_local(wall).size == 1
  end

  # Local date of an instant.
  def local_date(instant) = instant.in_time_zone(zone).to_date

  # [start, end) instants of a local date (23 to 25 hours on DST days).
  def day_bounds(date)
    [ zone.local(date.year, date.month, date.day), zone.local(date.year, date.month, date.day) + 1.day ]
  end
end
