module Trainer
  # Cancelled bookings of all own clients, read-only (DESIGN.md 6.2, 7.6).
  class CancellationsController < BaseController
    def index
      authorize Booking
      @bookings = policy_scope(Booking).includes(:client).recently_cancelled
    end
  end
end
