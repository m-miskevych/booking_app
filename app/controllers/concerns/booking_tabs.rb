# "Naplánované", "Minulé" and "Zrušené" booking tabs (DESIGN.md 6.6, 7.6). An invalid `tab`
# falls back to "planned".
module BookingTabs
  extend ActiveSupport::Concern

  BOOKING_TABS = %w[planned past cancelled].freeze

  private

  # `scope` is already limited by the actor's policy scope (and to one client for the trainer).
  def load_booking_tab(scope, tab_param)
    @tab = BOOKING_TABS.include?(tab_param) ? tab_param : "planned"
    now = Time.current
    @bookings =
      case @tab
      when "past" then scope.past(now)
      when "cancelled" then scope.recently_cancelled
      else scope.planned(now)
      end
  end

  # The trainer's view of one own client's bookings, through the policy scope.
  def load_client_bookings(client, tab_param)
    load_booking_tab(policy_scope(Booking).where(client_id: client.id), tab_param)
  end
end
