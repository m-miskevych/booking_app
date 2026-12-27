module Client
  # Available times of the client's own trainer and the client's own sessions (DESIGN.md 6.2, 6.5).
  class CalendarsController < BaseController
    include ScalarParams

    def show
      @date = TimeInput.date_or_nil(scalar_param(:date)) || Time.zone.today
      @slots = Availability::AvailableSlots.call(client: current_user, date: @date)
      from, to = TimeInput.day_bounds(@date)
      @sessions = policy_scope(Booking).confirmed.where("starts_at < ? AND ends_at > ?", to, from).order(:starts_at)
    end
  end
end
