module Trainer
  # Trainer booking form and booking details (DESIGN.md 6.2). Rules live in Bookings::Create.
  class BookingsController < BaseController
    include ScalarParams
    include ReturnNavigation

    def new
      authorize Booking, :create?
      @values = {
        client_id: nil,
        date: (TimeInput.date_or_nil(scalar_param(:date)) || Time.zone.today).iso8601,
        start_time: prefilled_start_time
      }
      load_clients
    end

    def create
      authorize Booking, :create?
      result = Bookings::Create.call(actor: current_user, client_id: scalar_param(:client_id),
        date: scalar_param(:date), start_time: scalar_param(:start_time))
      if result.success?
        return_to = trainer_calendar_path(date: scalar_param(:date), view: "day")
        redirect_to trainer_booking_path(result.record, return_to: return_to), status: :see_other,
          notice: t("flash.booking_confirmed")
      else
        @values = { client_id: scalar_param(:client_id), date: scalar_param(:date), start_time: scalar_param(:start_time) }
        @errors = result.errors
        load_clients
        render :new, status: (result.conflict? ? :conflict : :unprocessable_entity)
      end
    end

    def show
      @booking = policy_scope(Booking).includes(:client).find(params[:id])
      authorize @booking
      @back_path = safe_return_path(scalar_param(:return_to))
    end

    private

    def load_clients
      @clients = policy_scope(User).bookable.order(:name, :id)
    end

    def prefilled_start_time
      value = scalar_param(:start_time)
      AvailabilityHelper::HALF_HOUR_TIMES.include?(value) ? value : nil
    end
  end
end
