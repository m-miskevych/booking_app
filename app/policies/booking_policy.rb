# Booking visibility (DESIGN.md 5.5). Actions on single bookings are added with the
# booking steps; until then everything except the scope is denied.
class BookingPolicy < ApplicationPolicy
  class Scope < ApplicationPolicy::Scope
    # Trainer: bookings of the trainer. Client: own bookings.
    def resolve
      if user&.trainer?
        scope.where(trainer_id: user.id)
      elsif user&.client?
        scope.where(client_id: user.id)
      else
        scope.none
      end
    end
  end
end
