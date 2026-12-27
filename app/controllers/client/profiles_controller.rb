module Client
  # Own name, email and booking tabs (DESIGN.md 6.2, 6.5, 7.6).
  class ProfilesController < BaseController
    include ScalarParams
    include BookingTabs

    def show
      load_booking_tab(policy_scope(Booking).includes(:trainer), scalar_param(:tab))
    end
  end
end
