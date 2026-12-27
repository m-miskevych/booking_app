require "net/smtp"

module Invitations
  # Sends (or resends) the invitation of an own client through Devise Invitable
  # (DESIGN.md 5.3, 7.7, 7.10). The email is sent synchronously; if delivery
  # fails the token and timestamps are rolled back.
  class Send
    DELIVERY_ERRORS = User::EMAIL_DELIVERY_ERRORS

    def self.call(**kwargs) = new(**kwargs).call

    def initialize(actor:, client:)
      @actor = actor
      @client = client
    end

    def call
      raise ArgumentError, "actor must be a trainer" unless @actor.trainer?

      ActiveRecord::Base.transaction do
        trainer = User.lock.find(@actor.id)
        now = Time.current
        client = User.lock.find_by!(id: @client.id, trainer_id: @actor.id, role: "client")

        error = rejection(client, now)
        next Result.invalid(client, errors: { base: [ error ] }) if error

        client.invite!(trainer)
        Result.success(client)
      end
    rescue *DELIVERY_ERRORS => e
      Rails.logger.error("Invitation email could not be sent (#{e.class})")
      Result.invalid(User.find(@client.id), errors: { base: [ :email_delivery_failed ] })
    end

    private

    def rejection(client, now)
      return :client_inactive unless client.active?
      return :already_completed if client.completed?

      :invitation_still_valid if client.invitation_state(now) == :valid
    end
  end
end
