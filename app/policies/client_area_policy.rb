# Headless policy for the /client area: clients who may log in (active, completed).
class ClientAreaPolicy < ApplicationPolicy
  def access? = user&.client? == true && user.can_log_in?
end
