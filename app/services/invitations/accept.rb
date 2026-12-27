module Invitations
  # Completes the invited client's account (DESIGN.md 5.3). Needs a valid token
  # (state "Valid", 4.6), an active client and a strong password. Services have
  # no session; the controller signs the client in.
  class Accept
    # Finds the invited client by the raw token. Nil for an unknown token.
    def self.find_client(token, lock: false)
      return if token.blank?

      scope = lock ? User.lock : User
      scope.find_by(invitation_token: Devise.token_generator.digest(User, :invitation_token, token.to_s))
    end

    def self.call(**kwargs) = new(**kwargs).call

    def initialize(token:, password:, password_confirmation:)
      @token = token
      @password = password
      @password_confirmation = password_confirmation
    end

    def call
      ActiveRecord::Base.transaction do
        client = self.class.find_client(@token, lock: true)
        next Result.invalid(nil, errors: { base: [ :invitation_invalid ] }) unless client&.client? && client.invitation_state == :valid
        next Result.invalid(client, errors: { base: [ :client_inactive ] }) unless client.active?

        client.password = @password.to_s
        client.password_confirmation = @password_confirmation.to_s
        if client.accept_invitation!
          Result.success(client)
        else
          Result.invalid(client, errors: Result.errors_of(client))
        end
      end
    end
  end
end
