module Trainer
  # Client list, create, edit and details (DESIGN.md 6.2). Business rules live
  # in Clients::Create and Clients::Update.
  class ClientsController < BaseController
    include ScalarParams
    include BookingTabs

    require_hash_params :user, only: [ :create, :update ]

    def index
      authorize User
      @clients = policy_scope(User).order(:name, :id)
    end

    def show
      @client = find_client
      authorize @client
      load_client_bookings(@client, scalar_param(:tab))
    end

    def new
      authorize User, :create?
      @client = User.new
    end

    def create
      authorize User
      result = Clients::Create.call(actor: current_user, **client_params)
      if result.success?
        redirect_to trainer_client_path(result.record), status: :see_other, notice: t("flash.client_created")
      else
        @client = result.record
        render :new, status: :unprocessable_entity
      end
    end

    def edit
      @client = find_client
      authorize @client, :update?
    end

    def update
      client = find_client
      authorize client
      result = Clients::Update.call(actor: current_user, client: client, **client_params)
      if result.success?
        redirect_to trainer_client_path(result.record), status: :see_other, notice: t("flash.client_updated")
      else
        @client = result.record
        render :edit, status: :unprocessable_entity
      end
    end

    private

    def find_client
      policy_scope(User).find(params[:id])
    end

    # Only name and email; role, trainer, activity and invitation fields never come from input (5.5).
    def client_params
      permitted = params.fetch(:user, {}).permit(:name, :email)
      { name: permitted[:name], email: permitted[:email] }
    end
  end
end
