module Client
  # Booking summary, confirmation and details for the client (DESIGN.md 6.2, 6.5).
  # The client is always current_user; no client or trainer comes from input (5.5).
  class BookingsController < BaseController
    include ScalarParams
    include ReturnNavigation

    def new
      authorize Booking, :create?
      result = Bookings::Create.preview(actor: current_user, date: scalar_param(:date), start_time: scalar_param(:start_time))
      render_outcome(result)
    end

    def create
      authorize Booking, :create?
      result = Bookings::Create.call(actor: current_user, date: scalar_param(:date), start_time: scalar_param(:start_time),
        late_cancellation_acknowledged: scalar_param(:late_cancellation_acknowledged) == "true")
      if result.success?
        return_to = client_calendar_path(date: scalar_param(:date))
        redirect_to client_booking_path(result.record, return_to: return_to), status: :see_other,
          notice: t("flash.booking_confirmed")
      else
        render_outcome(result, submitted: true)
      end
    end

    def show
      @booking = policy_scope(Booking).includes(:trainer).find(params[:id])
      authorize @booking
      @back_path = safe_return_path(scalar_param(:return_to))
    end

    private

    # Maps a service result to the summary page or, for a taken time, the refreshed calendar (6.4).
    def render_outcome(result, submitted: false)
      @date_value = scalar_param(:date)
      @start_value = scalar_param(:start_time)
      case result.status
      when :success, :confirmation_required
        @booking = result.record
        @warning = result.warning
        render :new, status: (submitted ? :unprocessable_entity : :ok)
      when :conflict
        @conflict_errors = result.errors
        load_calendar
        render "client/calendars/show", status: :conflict
      else
        @errors = result.errors
        render :new, status: :unprocessable_entity
      end
    end

    def load_calendar
      @date = TimeInput.date_or_nil(@date_value) || Time.zone.today
      @slots = Availability::AvailableSlots.call(client: current_user, date: @date)
      from, to = TimeInput.day_bounds(@date)
      @sessions = policy_scope(Booking).confirmed.where("starts_at < ? AND ends_at > ?", to, from).order(:starts_at)
    end
  end
end
