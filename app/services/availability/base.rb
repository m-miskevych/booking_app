module Availability
  # Shared helpers of the availability services (DESIGN.md 7.5, 7.9).
  class Base
    OVERLAP_CONSTRAINT = "availability_ranges_no_overlap".freeze

    def self.call(**kwargs) = new(**kwargs).call

    private

    # Runs the block in a transaction after locking the trainer row; `now` is read after the lock (7.9).
    def locked
      raise ArgumentError, "actor must be a trainer" unless @actor.trainer?

      ActiveRecord::Base.transaction do
        User.lock.find(@actor.id)
        yield Time.current
      end
    end

    # Parses a date and time; returns the instant or records the error under `field`.
    def parse_time(errors, field, date, time)
      return add(errors, field, :blank) && nil if time.blank?
      return nil unless date

      TimeInput.parse(date: date, time: time)
    rescue TimeInput::Error => e
      add(errors, field, e.key) && nil
    end

    def add(errors, field, key)
      (errors[field] ||= []) << key
      true
    end

    def check_half_hour(errors, field, instant)
      add(errors, field, :not_half_hour) if instant && !TimeInput.half_hour?(instant)
    end

    def other_ranges_overlapping(starts_at, ends_at, except: nil)
      scope = AvailabilityRange.where(trainer_id: @actor.id).where("starts_at < ? AND ends_at > ?", ends_at, starts_at)
      except ? scope.where.not(id: except.id) : scope
    end

    # Confirmed bookings of the trainer overlapping any removed portion [from, to).
    def blocking_bookings(portions)
      portions.flat_map do |from, to|
        Booking.confirmed.where(trainer_id: @actor.id).where("starts_at < ? AND ends_at > ?", to, from).to_a
      end.uniq.sort_by(&:starts_at)
    end

    def blocked_result(range, bookings, now)
      key = bookings.any? { |booking| booking.starts_at <= now } ? :session_in_progress : :bookings_affected
      Result.blocked(range, affected_bookings: bookings, errors: { base: [ key ] })
    end

    # Writes inside a savepoint; a database overlap violation becomes `invalid` (overlap).
    def guarded_write(range)
      ActiveRecord::Base.transaction(requires_new: true) { yield }
    rescue ActiveRecord::StatementInvalid => e
      raise unless e.cause.is_a?(PG::ExclusionViolation) && e.message.include?(OVERLAP_CONSTRAINT)

      range.reload if range.persisted? # drop the rejected in-memory values

      Result.invalid(range, errors: { base: [ :overlap ] })
    end
  end
end
