FactoryBot.define do
  factory :user do
    sequence(:name) { |n| "Používateľ #{n}" }
    sequence(:email) { |n| "user#{n}@example.com" }
    password { "Heslo-12345678" }

    factory :trainer do
      role { "trainer" }
      trainer_id { nil }
    end

    # Created by the trainer, no password, invitation not sent.
    factory :incomplete_client do
      role { "client" }
      trainer
      password { nil }
      active { true }

      # Completed account: invitation accepted, password set.
      factory :completed_client do
        password { "Heslo-12345678" }
        invitation_accepted_at { Time.current }
      end

      factory :deactivated_client do
        password { "Heslo-12345678" }
        invitation_accepted_at { Time.current }
        active { false }
      end

      factory :client_with_valid_invitation do
        invitation_token { SecureRandom.hex(20) }
        invitation_created_at { 1.hour.ago }
        invitation_sent_at { 1.hour.ago }
      end

      factory :client_with_expired_invitation do
        invitation_token { SecureRandom.hex(20) }
        invitation_created_at { 4.days.ago }
        invitation_sent_at { 4.days.ago }
      end
    end
  end
end
