# Cancelling a booking, shared by both roles (DESIGN.md 6.2, 7.4). The booking is
# loaded through the actor's policy scope (404 for anything else); the rules live
# in Bookings::Cancel.
class BookingCancellationsController < ApplicationController
  include ScalarParams
  include ReturnNavigation

  before_action :authenticate_user!

  def update
    @booking = policy_scope(Booking).find(params[:id])
    authorize @booking, :cancel?
    @back_path = safe_return_path(scalar_param(:return_to))
    acknowledged = scalar_param(:late_cancellation_acknowledged) == "true"
    result = Bookings::Cancel.call(actor: current_user, booking: @booking, late_cancellation_acknowledged: acknowledged)
    if result.success?
      redirect_to booking_details_path(@booking), status: :see_other, notice: t("flash.booking_cancelled")
    else
      @booking = result.record || @booking
      @errors = result.errors
      @warning = result.warning
      render "#{area}/bookings/show", status: :unprocessable_entity
    end
  end

  private

  def area = current_user.trainer? ? "trainer" : "client"

  def booking_details_path(booking)
    if current_user.trainer?
      trainer_booking_path(booking, return_to: @back_path)
    else
      client_booking_path(booking, return_to: @back_path)
    end
  end
end
