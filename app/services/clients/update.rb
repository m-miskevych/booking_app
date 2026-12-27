module Clients
  # Changes name and email of an own client (DESIGN.md 7.7). A changed email
  # clears an unused password reset token (Devise) and, before the account is
  # completed, the invitation, so the old link stops working.
  class Update
    def self.call(**kwargs) = new(**kwargs).call

    def initialize(actor:, client:, name:, email:)
      @actor = actor
      @client = client
      @name = name
      @email = email
    end

    def call
      raise ArgumentError, "actor must be a trainer" unless @actor.trainer?

      ActiveRecord::Base.transaction do
        User.lock.find(@actor.id)
        client = @submitted = User.lock.find_by!(id: @client.id, trainer_id: @actor.id, role: "client")
        client.assign_attributes(name: @name, email: @email)
        client.valid? # Devise normalizes (strips, downcases) the email in validation
        clear_invitation(client) if client.will_save_change_to_email? && client.invitation_accepted_at.nil?

        if client.save
          Result.success(client)
        else
          Result.invalid(client, errors: Result.errors_of(client))
        end
      end
    rescue ActiveRecord::RecordNotUnique
      # The record holding the submitted values, so the form keeps the input.
      record = @submitted || @client
      record.errors.add(:email, :taken)
      Result.invalid(record, errors: Result.errors_of(record))
    end

    private

    def clear_invitation(client)
      client.assign_attributes(invitation_token: nil, invitation_created_at: nil, invitation_sent_at: nil)
    end
  end
end
