module Availability
  # Times a client can book on one local date (DESIGN.md 7.2). Read-only: nothing
  # is stored or reserved, and no lock is taken.
  class AvailableSlots
    STEP = 30.minutes
    NOTICE = 6.hours

    def self.call(**kwargs) = new(**kwargs).call

    def initialize(client:, date:)
      @client = client
      @date = date.is_a?(Date) ? date : TimeInput.parse_date(date)
    end

    def call
      return [] unless @client.can_be_booked?

      now = Time.current
      day_start, day_end = TimeInput.day_bounds(@date)
      bookings = confirmed_bookings(day_start, day_end)
      merged_intervals(day_start, day_end).flat_map do |from, to|
        candidates(from, to).select do |start|
          finish = start + Booking::DURATION
          TimeInput.local_date(start) == @date &&
            TimeInput.unambiguous_local?(start) &&
            start - now >= NOTICE &&
            bookings.none? { |booking| booking.starts_at < finish && booking.ends_at > start }
        end.map { |start| [ start, start + Booking::DURATION ] }
      end
    end

    private

    def trainer_id = @client.trainer_id

    def confirmed_bookings(day_start, day_end)
      Booking.confirmed.where(trainer_id: trainer_id)
        .where("starts_at < ? AND ends_at > ?", day_end, day_start - Booking::DURATION).to_a
    end

    # Ranges intersecting the date, with touching or overlapping ranges merged.
    def merged_intervals(day_start, day_end)
      ranges = AvailabilityRange.where(trainer_id: trainer_id)
        .where("starts_at < ? AND ends_at > ?", day_end, day_start).order(:starts_at)
      ranges.each_with_object([]) do |range, merged|
        if merged.any? && range.starts_at <= merged.last[1]
          merged.last[1] = [ merged.last[1], range.ends_at ].max
        else
          merged << [ range.starts_at, range.ends_at ]
        end
      end
    end

    # Starts every 30 minutes (UTC steps) from the interval start; the whole session must fit.
    def candidates(from, to)
      starts = []
      start = from
      while start + Booking::DURATION <= to
        starts << start
        start += STEP
      end
      starts
    end
  end
end
