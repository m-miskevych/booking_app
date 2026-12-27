module Trainer
  # POST /trainer/clients/:client_id/invitation (DESIGN.md 6.2): send or resend.
  class ClientInvitationsController < BaseController
    include BookingTabs

    rate_limit to: 5, within: 1.hour, only: :create, name: "invitation_client",
      by: -> { "#{current_user.id}:#{params[:client_id]}" },
      store: RateLimits::STORE, with: -> { render_too_many_requests }

    def create
      client = policy_scope(User).find(params[:client_id])
      authorize client, :send_invitation?
      result = Invitations::Send.call(actor: current_user, client: client)
      if result.success?
        redirect_to trainer_client_path(client), status: :see_other, notice: t("flash.invitation_sent")
      else
        @client = result.record
        @error_keys = result.errors[:base]
        load_client_bookings(client, nil)
        render "trainer/clients/show", status: :unprocessable_entity
      end
    end
  end
end
