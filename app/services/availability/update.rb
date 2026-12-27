module Availability
  # Changes the start or end of a range on its own date (DESIGN.md 7.5, SPEC 3.2).
  class Update < Base
    def initialize(actor:, range:, start_time:, end_time:)
      @actor = actor
      @range = range
      @start_time = start_time
      @end_time = end_time
    end

    def call
      locked do |now|
        range = AvailabilityRange.lock.find_by!(id: @range.id, trainer_id: @actor.id)
        next Result.invalid(range, errors: { base: [ :elapsed ] }) if range.ends_at <= now

        errors = {}
        date = TimeInput.local_date(range.starts_at)
        starts_at = parse_time(errors, :start_time, date, @start_time)
        ends_at = parse_time(errors, :end_time, date, @end_time)
        validate_times(errors, range, starts_at, ends_at, now)
        next Result.invalid(range, errors: errors) if errors.any?

        next Result.invalid(range, errors: { base: [ :overlap ] }) if other_ranges_overlapping(starts_at, ends_at, except: range).exists?

        blocking = blocking_bookings(removed_portions(range, starts_at, ends_at))
        next blocked_result(range, blocking, now) if blocking.any?

        guarded_write(range) do
          range.update!(starts_at: starts_at, ends_at: ends_at)
          Result.success(range)
        end
      end
    end

    private

    def validate_times(errors, range, starts_at, ends_at, now)
      check_half_hour(errors, :start_time, starts_at)
      check_half_hour(errors, :end_time, ends_at)
      add(errors, :end_time, :end_not_after_start) if starts_at && ends_at && ends_at <= starts_at
      if range.starts_at <= now
        add(errors, :start_time, :start_locked) if starts_at && starts_at != range.starts_at
      elsif starts_at && starts_at < now
        add(errors, :start_time, :start_in_past)
      end
      add(errors, :end_time, :end_in_past) if ends_at && ends_at < now
    end

    # Old range minus new range: up to two portions.
    def removed_portions(range, starts_at, ends_at)
      portions = []
      portions << [ range.starts_at, [ starts_at, range.ends_at ].min ] if starts_at > range.starts_at
      portions << [ [ ends_at, range.starts_at ].max, range.ends_at ] if ends_at < range.ends_at
      portions
    end
  end
end
