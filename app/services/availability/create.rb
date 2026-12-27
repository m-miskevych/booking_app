module Availability
  # Creates an availability range on one local date (DESIGN.md 7.5, SPEC 3.1).
  class Create < Base
    def initialize(actor:, date:, start_time:, end_time:)
      @actor = actor
      @date = date
      @start_time = start_time
      @end_time = end_time
    end

    def call
      locked do |now|
        errors = {}
        date = parse_date(errors)
        starts_at = parse_time(errors, :start_time, date, @start_time)
        ends_at = parse_time(errors, :end_time, date, @end_time)
        check_half_hour(errors, :start_time, starts_at)
        check_half_hour(errors, :end_time, ends_at)
        add(errors, :end_time, :end_not_after_start) if starts_at && ends_at && ends_at <= starts_at
        add(errors, :start_time, :start_in_past) if starts_at && starts_at < now
        next Result.invalid(AvailabilityRange.new, errors: errors) if errors.any?

        range = AvailabilityRange.new(trainer_id: @actor.id, starts_at: starts_at, ends_at: ends_at)
        next Result.invalid(range, errors: { base: [ :overlap ] }) if other_ranges_overlapping(starts_at, ends_at).exists?

        guarded_write(range) do
          range.save!
          Result.success(range)
        end
      end
    end

    private

    def parse_date(errors)
      return add(errors, :date, :blank) && nil if @date.blank?

      TimeInput.parse_date(@date)
    rescue TimeInput::Error => e
      add(errors, :date, e.key) && nil
    end
  end
end
