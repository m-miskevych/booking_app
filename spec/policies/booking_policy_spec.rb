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

  it "allows both roles to create and nobody else (the service decides for whom)" do
    expect(described_class.new(trainer, Booking).create?).to be(true)
    expect(described_class.new(client, Booking).create?).to be(true)
    expect(described_class.new(nil, Booking).create?).to be(false)
  end

  it "shows a booking only to its own trainer and its own client" do
    expect(described_class.new(trainer, own).show?).to be(true)
    expect(described_class.new(client, own).show?).to be(true)
    expect(described_class.new(other_client, own).show?).to be(false)
    expect(described_class.new(foreign.trainer, own).show?).to be(false)
    expect(described_class.new(trainer, foreign).show?).to be(false)
    expect(described_class.new(nil, own).show?).to be(false)
  end
end

RSpec.describe BookingPolicy, "cancellation" do
  let(:trainer) { create(:trainer) }
  let(:client) { create(:completed_client, trainer: trainer) }
  let(:booking) { create(:late_cancelled_booking, trainer: trainer, client: client) }

  it "lets the booking's trainer and client cancel, and nobody else" do
    expect(described_class.new(trainer, booking).cancel?).to be(true)
    expect(described_class.new(client, booking).cancel?).to be(true)
    expect(described_class.new(create(:trainer), booking).cancel?).to be(false)
    expect(described_class.new(create(:completed_client, trainer: trainer), booking).cancel?).to be(false)
  end

  it "lets only the booking's trainer remove the marker (SPEC 15.2)" do
    expect(described_class.new(trainer, booking).remove_late_cancellation?).to be(true)
    expect(described_class.new(client, booking).remove_late_cancellation?).to be(false)
    expect(described_class.new(create(:trainer), booking).remove_late_cancellation?).to be(false)
  end

  it "limits the cancellations overview to trainers" do
    expect(described_class.new(trainer, Booking).index?).to be(true)
    expect(described_class.new(client, Booking).index?).to be(false)
  end
end
