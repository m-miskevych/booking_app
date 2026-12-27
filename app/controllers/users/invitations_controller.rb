module Users
  # Invitation acceptance (DESIGN.md 5.3, 6.2). Only the two acceptance routes
  # exist; creating invitations is done by Invitations::Send. Opening the link
  # or a failed submission never consumes the token.
  class InvitationsController < DeviseController
    require_hash_params :user, only: :update

    rate_limit to: 10, within: 3.minutes, only: :update, name: "invitation_update_ip",
      store: RateLimits::STORE, with: -> { render_too_many_requests }

    prepend_before_action :require_no_authentication, only: [ :edit, :update ]

    def edit
      token = params[:invitation_token].to_s
      client = Invitations::Accept.find_client(token)
      return render_unusable(client) unless client&.invitation_acceptable?

      self.resource = client
      @invitation_token = token
    end

    def update
      permitted = params.fetch(:user, {}).permit(:invitation_token, :password, :password_confirmation)
      @invitation_token = permitted[:invitation_token].to_s
      result = Invitations::Accept.call(
        token: @invitation_token, password: permitted[:password], password_confirmation: permitted[:password_confirmation]
      )

      if result.success?
        sign_in(:user, result.record)
        redirect_to client_calendar_path, status: :see_other, notice: t("flash.account_created")
      elsif result.record.nil? || result.error?(:client_inactive)
        render_unusable(result.record)
      else
        self.resource = result.record
        render :edit, status: :unprocessable_entity
      end
    end

    private

    # Invalid, expired or used token: message and no form. A deactivated client
    # sees the deactivation message instead (SPEC 7.1).
    def render_unusable(client)
      @deactivated = client&.client? && !client.active? && client.invitation_state == :valid
      render :unusable, status: :unprocessable_entity
    end
  end
end
