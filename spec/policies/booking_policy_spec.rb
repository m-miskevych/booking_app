require "rails_helper"

RSpec.describe BookingPolicy do
  let(:trainer) { create(:trainer) }
  let(:client) { create(:completed_client, trainer: trainer) }
  let(:other_client) { create(:completed_client, trainer: trainer) }
  let!(:own) { create(:booking, trainer: trainer, client: client) }
  let!(:other_own) { create(:booking, trainer: trainer, client: other_client, starts_at: Time.utc(2030, 1, 7, 12, 0)) }
  let!(:foreign) { create(:booking) }

  it "scopes a trainer to bookings of their own clients and a client to their own bookings" do
    expect(described_class::Scope.new(trainer, Booking).resolve).to contain_exactly(own, other_own)
    expect(described_class::Scope.new(client, Booking).resolve).to contain_exactly(own)
    expect(described_class::Scope.new(nil, Booking).resolve).to be_empty
  end
end
