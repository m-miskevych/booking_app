# GET /: the role calendar for a logged-in user, otherwise the login page.
class HomeController < ApplicationController
  def show
    skip_authorization
    if user_signed_in?
      redirect_to role_home_path(current_user), status: :see_other
    else
      redirect_to new_user_session_path, status: :see_other
    end
  end
end
