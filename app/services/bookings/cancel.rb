module Bookings
  # Cancels a confirmed booking for its trainer or its client (DESIGN.md 7.4).
  # The controller has already loaded the booking through the actor's policy scope.
  # A client cancelling with less than 12 h left (real elapsed time) gets the late
  # cancellation marker after acknowledging the warning; a trainer never does.
  class Cancel
    LATE_CANCELLATION_LIMIT = Bookings::Create::LATE_CANCELLATION_LIMIT

    def self.call(**kwargs) = new(**kwargs).call

    def initialize(actor:, booking:, late_cancellation_acknowledged: false)
      @actor = actor
      @booking = booking
      @acknowledged = late_cancellation_acknowledged == true
    end

    def call
      ActiveRecord::Base.transaction do
        User.lock.find(@booking.trainer_id)
        now = Time.current # read after the lock (7.9)
        booking = Booking.find(@booking.id)
        next Result.invalid(booking, errors: { base: [ :not_participant ] }) unless participant?(booking)
        next Result.invalid(booking, errors: { base: [ :already_cancelled ] }) unless booking.confirmed?
        next Result.invalid(booking, errors: { base: [ :start_in_past ] }) unless booking.starts_at > now

        late = @actor.client? && booking.starts_at - now < LATE_CANCELLATION_LIMIT
        next Result.confirmation_required(booking, warning: :late_cancellation) if late && !@acknowledged

        booking.update!(status: "cancelled", cancelled_at: now, cancelled_by_id: @actor.id, late_cancellation: late)
        Result.success(booking)
      end
    end

    private

    def participant?(booking)
      booking.trainer_id == @actor.id || booking.client_id == @actor.id
    end
  end
end
