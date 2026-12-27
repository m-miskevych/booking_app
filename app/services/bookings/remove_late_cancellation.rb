module Bookings
  # The booking's trainer removes the late cancellation marker; the booking stays
  # cancelled with its original cancellation time and actor (DESIGN.md 7.4, SPEC 15.2).
  class RemoveLateCancellation
    def self.call(**kwargs) = new(**kwargs).call

    def initialize(actor:, booking:)
      @actor = actor
      @booking = booking
    end

    def call
      ActiveRecord::Base.transaction do
        User.lock.find(@booking.trainer_id)
        booking = Booking.find(@booking.id)
        next Result.invalid(booking, errors: { base: [ :not_booking_trainer ] }) unless @actor.trainer? && booking.trainer_id == @actor.id
        next Result.invalid(booking, errors: { base: [ :not_late_cancellation ] }) unless booking.cancelled? && booking.late_cancellation?

        booking.update!(late_cancellation: false)
        Result.success(booking)
      end
    end
  end
end
