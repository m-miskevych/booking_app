module Bookings
  # Creates a confirmed 60-minute booking for a trainer or a client (DESIGN.md 7.3).
  # The checks run in the documented order after the trainer row is locked (7.9);
  # the first failing check decides the result.
  class Create
    OVERLAP_CONSTRAINT = "bookings_no_overlap".freeze
    NOTICE = Availability::AvailableSlots::NOTICE
    LATE_CANCELLATION_LIMIT = 12.hours

    def self.call(**kwargs) = new(**kwargs).call

    # Checks 1-8 without writing and without a lock, for the client's booking summary
    # (7.3). Success or confirmation_required carries an unsaved booking.
    def self.preview(**kwargs) = new(**kwargs).preview

    def initialize(actor:, date:, start_time:, client_id: nil, late_cancellation_acknowledged: false)
      @actor = actor
      @date = date
      @start_time = start_time
      @client_id = client_id
      @acknowledged = late_cancellation_acknowledged == true
    end

    def call
      ActiveRecord::Base.transaction do
        User.lock.find(trainer_id)
        now = Time.current # read after the lock (7.9)
        outcome = check(now)
        next outcome if outcome.is_a?(Result)

        insert(outcome)
      end
    end

    def preview
      outcome = check(Time.current)
      outcome.is_a?(Result) ? outcome : Result.success(outcome)
    end

    private

    def trainer_actor? = @actor.trainer?

    def trainer_id = trainer_actor? ? @actor.id : @actor.trainer_id

    # Returns a Result for a failed check (or a required acknowledgement), otherwise the unsaved booking.
    def check(now)
      errors = missing_fields
      return Result.invalid(nil, errors: errors) if errors.any?

      client = resolve_client
      return Result.invalid(nil, errors: not_bookable_errors) unless client

      starts_at, errors = parse_start
      return Result.invalid(nil, errors: errors) if errors.any?
      return Result.invalid(nil, errors: { start_time: [ :start_in_past ] }) if starts_at <= now

      unless trainer_actor?
        return Result.invalid(nil, errors: { start_time: [ :notice_too_short ] }) if starts_at - now < NOTICE
        return Result.conflict(nil, errors: { base: [ :not_available ] }) unless inside_availability?(starts_at)
      end
      return Result.conflict(nil, errors: { base: [ :time_taken ] }) if overlapping_booking?(starts_at)

      booking = build(client, starts_at)
      if !trainer_actor? && starts_at - now < LATE_CANCELLATION_LIMIT && !@acknowledged
        return Result.confirmation_required(booking, warning: :late_cancellation)
      end

      booking
    end

    def missing_fields
      errors = {}
      errors[:client_id] = [ :blank ] if trainer_actor? && @client_id.blank?
      errors[:date] = [ :blank ] if @date.blank?
      errors[:start_time] = [ :blank ] if @start_time.blank?
      errors
    end

    # A trainer's own active, completed client, or the client actor itself reloaded
    # after the lock. Foreign and nonexistent ids give the same answer (D11).
    def resolve_client
      client =
        if trainer_actor?
          User.find_by(id: @client_id, role: "client", trainer_id: @actor.id)
        else
          User.find_by(id: @actor.id, role: "client")
        end
      client if client&.can_be_booked?
    end

    def not_bookable_errors
      trainer_actor? ? { client_id: [ :client_not_bookable ] } : { base: [ :client_not_bookable ] }
    end

    def parse_start
      errors = {}
      starts_at = nil
      begin
        date = TimeInput.parse_date(@date)
      rescue TimeInput::Error => e
        errors[:date] = [ e.key ]
      end
      begin
        starts_at = TimeInput.parse(date: date, time: @start_time) if date
      rescue TimeInput::Error => e
        errors[:start_time] = [ e.key ]
      end
      errors[:start_time] = [ :not_half_hour ] if starts_at && !TimeInput.half_hour?(starts_at)
      [ starts_at, errors ]
    end

    # The whole session must lie inside the merged availability, also across adjacent ranges.
    def inside_availability?(starts_at)
      ends_at = starts_at + Booking::DURATION
      covered_until = starts_at
      ranges = AvailabilityRange.where(trainer_id: trainer_id)
        .where("starts_at < ? AND ends_at > ?", ends_at, starts_at).order(:starts_at)
      ranges.each do |range|
        break if range.starts_at > covered_until

        covered_until = [ covered_until, range.ends_at ].max
      end
      covered_until >= ends_at
    end

    def overlapping_booking?(starts_at)
      Booking.confirmed.where(trainer_id: trainer_id)
        .where("starts_at < ? AND ends_at > ?", starts_at + Booking::DURATION, starts_at).exists?
    end

    def build(client, starts_at)
      Booking.new(trainer_id: trainer_id, client: client, created_by_id: @actor.id, starts_at: starts_at, ends_at: starts_at + Booking::DURATION,
        status: "confirmed", late_cancellation: false)
    end

    # The exclusion constraint is the last line of defense (4.5).
    def insert(booking)
      ActiveRecord::Base.transaction(requires_new: true) do
        booking.save!
        Result.success(booking)
      end
    rescue ActiveRecord::StatementInvalid => e
      raise unless e.cause.is_a?(PG::ExclusionViolation) && e.message.include?(OVERLAP_CONSTRAINT)

      Result.conflict(nil, errors: { base: [ :time_taken ] })
    end
  end
end
