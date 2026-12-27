module Trainer
  # PATCH /trainer/clients/:client_id/activation (DESIGN.md 6.2). Only "true" and
  # "false" are accepted; anything else is a malformed request.
  class ClientActivationsController < BaseController
    include BookingTabs

    ACTIVE_VALUES = { "true" => true, "false" => false }.freeze

    def update
      client = policy_scope(User).find(params[:client_id])
      authorize client, :change_activation?
      raise ActionController::BadRequest unless ACTIVE_VALUES.key?(params[:active])

      active = ACTIVE_VALUES.fetch(params[:active])
      result = Clients::ChangeActivation.call(actor: current_user, client: client, active: active)
      if result.success?
        redirect_to trainer_client_path(client), status: :see_other,
          notice: t(active ? "flash.client_activated" : "flash.client_deactivated")
      else
        @client = result.record
        @error_keys = result.errors[:base]
        @affected_bookings = result.affected_bookings
        load_client_bookings(client, nil)
        render "trainer/clients/show", status: :unprocessable_entity
      end
    end
  end
end
