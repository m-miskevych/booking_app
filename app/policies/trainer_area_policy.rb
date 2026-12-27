# Headless policy for the /trainer area: trainers only.
class TrainerAreaPolicy < ApplicationPolicy
  def access? = user&.trainer? == true
end
