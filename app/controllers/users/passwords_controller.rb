module Users
  # Password recovery (DESIGN.md 5.4). Requests always get the generic answer
  # (Devise paranoid mode); User#send_reset_password_instructions skips
  # incomplete clients.
  class PasswordsController < Devise::PasswordsController
    require_hash_params :user, only: [ :create, :update ]

    rate_limit to: 5, within: 1.hour, only: :create, name: "reset_ip",
      store: RateLimits::STORE, with: -> { render_too_many_requests }
    rate_limit to: 3, within: 1.hour, only: :create, name: "reset_email",
      by: -> { submitted_email(:user, :email) || "no-email:#{request.remote_ip}" },
      store: RateLimits::STORE, with: -> { render_too_many_requests }
    rate_limit to: 10, within: 3.minutes, only: :update, name: "reset_update_ip",
      store: RateLimits::STORE, with: -> { render_too_many_requests }

    # The invalid-link page replaces Devise's redirect for a missing token.
    skip_before_action :assert_reset_token_passed, only: :edit

    # Opening the link never consumes it; an invalid, used or expired link
    # shows a message and an option to request a new one.
    def edit
      token = params[:reset_password_token].to_s
      user = User.with_reset_password_token(token)
      return render_invalid_token unless user&.reset_password_period_valid?

      self.resource = resource_class.new(reset_password_token: token)
      set_minimum_password_length
    end

    def update
      self.resource = resource_class.reset_password_by_token(resource_params)
      return render_invalid_token if resource.errors.include?(:reset_password_token)

      if resource.errors.empty?
        set_flash_message!(:notice, :updated_not_active)
        respond_with resource, location: after_resetting_password_path_for(resource)
      else
        set_minimum_password_length
        respond_with resource
      end
    end

    protected

    def resource_params
      permitted = params.fetch(resource_name, {}).permit(:email, :reset_password_token, :password, :password_confirmation)
      permitted[:password_confirmation] = permitted[:password_confirmation].to_s if permitted.key?(:password)
      permitted
    end

    private

    def render_invalid_token
      render "users/passwords/invalid_token", status: :unprocessable_entity
    end
  end
end
