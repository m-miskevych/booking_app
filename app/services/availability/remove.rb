module Availability
  # Removes a whole range or a part of it (DESIGN.md 7.5, SPEC 3.3).
  class Remove < Base
    def initialize(actor:, range:, start_time: nil, end_time: nil)
      @actor = actor
      @range = range
      @start_time = start_time
      @end_time = end_time
    end

    def call
      locked do |now|
        range = AvailabilityRange.lock.find_by!(id: @range.id, trainer_id: @actor.id)
        next Result.invalid(range, errors: { base: [ :elapsed ] }) if range.ends_at <= now

        if @start_time.nil? && @end_time.nil?
          remove_whole(range, now)
        elsif @start_time.blank? || @end_time.blank?
          errors = {}
          add(errors, :start_time, :blank) if @start_time.blank?
          add(errors, :end_time, :blank) if @end_time.blank?
          Result.invalid(range, errors: errors)
        else
          remove_part(range, now)
        end
      end
    end

    private

    def remove_whole(range, now)
      return Result.invalid(range, errors: { base: [ :start_locked ] }) if range.starts_at <= now

      blocking = blocking_bookings([ [ range.starts_at, range.ends_at ] ])
      return blocked_result(range, blocking, now) if blocking.any?

      range.destroy!
      Result.success(range)
    end

    def remove_part(range, now)
      errors = {}
      date = TimeInput.local_date(range.starts_at)
      from = parse_time(errors, :start_time, date, @start_time)
      to = parse_time(errors, :end_time, date, @end_time)
      return remove_whole(range, now) if errors.empty? && from == range.starts_at && to == range.ends_at

      validate_part(errors, range, from, to, now)
      return Result.invalid(range, errors: errors) if errors.any?

      blocking = blocking_bookings([ [ from, to ] ])
      return blocked_result(range, blocking, now) if blocking.any?

      guarded_write(range) { shrink_or_split(range, from, to) }
    end

    def validate_part(errors, range, from, to, now)
      check_half_hour(errors, :start_time, from)
      check_half_hour(errors, :end_time, to)
      add(errors, :end_time, :end_not_after_start) if from && to && to <= from
      add(errors, :start_time, :start_in_past) if from && from < now
      add(errors, :start_time, :outside_range) if from && from < range.starts_at
      add(errors, :end_time, :outside_range) if to && to > range.ends_at
    end

    def shrink_or_split(range, from, to)
      old_end = range.ends_at
      if from == range.starts_at
        range.update!(starts_at: to)
      elsif to == old_end
        range.update!(ends_at: from)
      else
        range.update!(ends_at: from)
        AvailabilityRange.create!(trainer_id: @actor.id, starts_at: to, ends_at: old_end)
      end
      Result.success(range)
    end
  end
end
