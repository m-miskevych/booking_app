FactoryBot.define do
  factory :booking do
    trainer
    client { association :completed_client, trainer: trainer }
    created_by { client }
    starts_at { Time.utc(2030, 1, 7, 9, 0) }
    status { "confirmed" }

    # Cancelled by the client, without the late cancellation marker.
    factory :cancelled_booking do
      status { "cancelled" }
      cancelled_at { Time.utc(2030, 1, 1, 9, 0) }
      cancelled_by { client }
      late_cancellation { false }

      factory :late_cancelled_booking do
        late_cancellation { true }
      end
    end
  end
end
