# Trainer self-registration (DESIGN.md 6.2). The role is always `trainer`;
# form input never sets role, trainer link, or any other protected value (5.5).
class TrainerRegistrationsController < ApplicationController
  require_hash_params :user, only: :create

  rate_limit to: 10, within: 1.hour, only: :create, name: "register_ip",
    store: RateLimits::STORE, with: -> { render_too_many_requests }

  before_action :skip_authorization
  before_action :redirect_signed_in_user

  def new
    @user = User.new
  end

  def create
    @user = User.new(registration_params.merge(role: "trainer", trainer_id: nil, active: true))
    if @user.save
      sign_in(:user, @user)
      redirect_to trainer_calendar_path, status: :see_other, notice: t("flash.trainer_registered")
    else
      render :new, status: :unprocessable_entity
    end
  end

  private

  def registration_params
    permitted = params.fetch(:user, {}).permit(:name, :email, :password, :password_confirmation)
    permitted[:password_confirmation] = permitted[:password_confirmation].to_s
    permitted
  end

  def redirect_signed_in_user
    redirect_to role_home_path(current_user), status: :see_other if user_signed_in?
  end
end
