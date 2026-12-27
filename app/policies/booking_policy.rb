# Booking access (DESIGN.md 5.5). Creating is open to both roles; the service decides
# for whom. A booking is visible to its trainer and to its client only; both may cancel
# it, only its trainer may remove the late cancellation marker.
class BookingPolicy < ApplicationPolicy
  def create? = user&.trainer? == true || user&.client? == true

  def show?
    return false unless record.is_a?(Booking) && user

    (user.trainer? && record.trainer_id == user.id) || (user.client? && record.client_id == user.id)
  end

  # Trainer cancellations overview (DESIGN.md 7.6); the rows come from the policy scope.
  def index? = user&.trainer? == true

  def cancel? = show?

  def remove_late_cancellation? = show? && user.trainer?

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
