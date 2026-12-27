# Availability belongs to its trainer (DESIGN.md 5.5). Clients never see ranges
# directly; they get times only through Availability::AvailableSlots.
class AvailabilityRangePolicy < ApplicationPolicy
  def create? = trainer?
  def update? = own_range?
  def destroy? = own_range?

  class Scope < ApplicationPolicy::Scope
    def resolve
      user&.trainer? ? scope.where(trainer_id: user.id) : scope.none
    end
  end

  private

  def trainer? = user&.trainer? == true

  def own_range?
    trainer? && record.is_a?(AvailabilityRange) && record.trainer_id == user.id
  end
end
