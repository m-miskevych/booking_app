FactoryBot.define do
  factory :availability_range do
    trainer
    starts_at { Time.utc(2030, 1, 7, 8, 0) }
    ends_at { Time.utc(2030, 1, 7, 12, 0) }
  end
end
