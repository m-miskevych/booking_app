module Clients
  # Deactivates or reactivates an own client (DESIGN.md 7.7). Deactivation is
  # blocked while the client has future confirmed bookings; nothing is cancelled.
  class ChangeActivation
    def self.call(**kwargs) = new(**kwargs).call

    def initialize(actor:, client:, active:)
      @actor = actor
      @client = client
      @active = active
    end

    def call
      raise ArgumentError, "actor must be a trainer" unless @actor.trainer?

      ActiveRecord::Base.transaction do
        User.lock.find(@actor.id)
        now = Time.current
        client = User.lock.find_by!(id: @client.id, trainer_id: @actor.id, role: "client")

        if @active
          client.update!(active: true)
          Result.success(client)
        else
          future = Booking.confirmed.where(client_id: client.id).where("starts_at > ?", now).order(:starts_at).to_a
          next Result.blocked(client, affected_bookings: future, errors: { base: [ :future_bookings ] }) if future.any?

          client.update!(active: false)
          Result.success(client)
        end
      end
    end
  end
end
