module Trainer
  # Removes the late cancellation marker of one own booking (DESIGN.md 6.2, 7.4).
  class LateCancellationsController < BaseController
    include ScalarParams
    include ReturnNavigation

    def destroy
      @booking = policy_scope(Booking).includes(:client).find(params[:booking_id])
      authorize @booking, :remove_late_cancellation?
      @back_path = safe_return_path(scalar_param(:return_to))
      result = Bookings::RemoveLateCancellation.call(actor: current_user, booking: @booking)
      if result.success?
        redirect_to trainer_booking_path(@booking, return_to: @back_path), status: :see_other,
          notice: t("flash.late_cancellation_removed")
      else
        @booking = result.record || @booking # the current state, not the one loaded before the lock
        @errors = result.errors
        render "trainer/bookings/show", status: :unprocessable_entity
      end
    end
  end
end
