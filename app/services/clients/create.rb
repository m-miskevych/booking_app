module Clients
  # Trainer creates a client record: active, no password, invitation not sent
  # (DESIGN.md 7.7). No email is sent.
  class Create
    def self.call(**kwargs) = new(**kwargs).call

    def initialize(actor:, name:, email:)
      @actor = actor
      @name = name
      @email = email
    end

    def call
      raise ArgumentError, "actor must be a trainer" unless @actor.trainer?

      client = User.new(name: @name, email: @email, role: "client", trainer_id: @actor.id, active: true)
      return Result.success(client) if client.save

      Result.invalid(client, errors: Result.errors_of(client))
    rescue ActiveRecord::RecordNotUnique
      # A concurrent request created the same email; the unique index is the last guard.
      client.errors.add(:email, :taken)
      Result.invalid(client, errors: Result.errors_of(client))
    end
  end
end
