# Client management by the trainer (DESIGN.md 5.5). The record is a client User;
# a trainer only ever reaches their own clients (`trainer_id`, never `invited_by`).
class UserPolicy < ApplicationPolicy
  def index? = trainer?
  def create? = trainer?
  def show? = own_client?
  def update? = own_client?
  def send_invitation? = own_client?
  def change_activation? = own_client?

  class Scope < ApplicationPolicy::Scope
    # Trainer: own clients. Client: only itself. Everyone else: nothing.
    def resolve
      if user&.trainer?
        scope.where(role: "client", trainer_id: user.id)
      elsif user&.client?
        scope.where(id: user.id)
      else
        scope.none
      end
    end
  end

  private

  def trainer? = user&.trainer? == true

  def own_client?
    trainer? && record.is_a?(User) && record.client? && record.trainer_id == user.id
  end
end
