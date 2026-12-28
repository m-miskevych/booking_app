module Trainer
  # Day and week calendar (DESIGN.md 6.5, 6.6, 7.8): own availability and confirmed bookings.
  class CalendarsController < BaseController
    include ScalarParams

    VIEWS = %w[day week].freeze

    def show
      @date = TimeInput.date_or_nil(scalar_param(:date)) || Time.zone.today
      resolve_view
      @days = @view == "week" ? week_days : [ @date ]
      load_entries
    end

    private

    # Remembered view (DESIGN.md 6.6): a valid `view` is stored in the session; without one the
    # stored view is used and counts as chosen. With none stored, the day view is rendered as
    # "not chosen" and the calendar_view controller decides.
    def resolve_view
      requested = scalar_param(:view)
      if VIEWS.include?(requested)
        session[:calendar_view] = requested
        @view = requested
        @view_chosen = true
      elsif VIEWS.include?(session[:calendar_view])
        @view = session[:calendar_view]
        @view_chosen = true
      else
        @view = "day"
        @view_chosen = false
      end
    end

    def week_days
      monday = @date.beginning_of_week(:monday)
      (0..6).map { |offset| monday + offset }
    end

    # Everything intersecting the displayed days, including bookings outside availability.
    def load_entries
      from = TimeInput.day_bounds(@days.first).first
      to = TimeInput.day_bounds(@days.last).last
      @ranges = policy_scope(AvailabilityRange).where("starts_at < ? AND ends_at > ?", to, from).order(:starts_at)
      @bookings = policy_scope(Booking).confirmed.where("starts_at < ? AND ends_at > ?", to, from)
        .includes(:client).order(:starts_at)
      @now = Time.current
    end
  end
end
