require "rails_helper"

# SPEC 15.2; DESIGN.md 7.4.
RSpec.describe Bookings::RemoveLateCancellation do
  let(:trainer) { create(:trainer) }
  let(:client) { create(:completed_client, trainer: trainer) }
  let!(:booking) { create(:late_cancelled_booking, trainer: trainer, client: client) }

  it "clears only the marker and keeps status, cancellation time and actor" do
    before = booking.attributes.slice("status", "cancelled_at", "cancelled_by_id", "starts_at")
    result = described_class.call(actor: trainer, booking: booking)

    expect(result).to be_success
    expect(booking.reload).to have_attributes(late_cancellation: false, status: "cancelled")
    expect(booking.attributes.slice("status", "cancelled_at", "cancelled_by_id", "starts_at")).to eq(before)
  end

  it "rejects the client, another trainer and a client of another trainer" do
    [ client, create(:trainer), create(:completed_client) ].each do |actor|
      result = described_class.call(actor: actor, booking: booking)

      expect(result).to be_invalid
      expect(result.errors).to eq(base: [ :not_booking_trainer ])
    end
    expect(booking.reload.late_cancellation).to be(true)
  end

  it "rejects a booking without marker and a confirmed booking" do
    plain = create(:cancelled_booking, trainer: trainer, client: client, starts_at: Time.utc(2030, 1, 8, 9))
    confirmed = create(:booking, trainer: trainer, client: client, starts_at: Time.utc(2030, 1, 9, 9))

    [ plain, confirmed ].each do |record|
      result = described_class.call(actor: trainer, booking: record)
      expect(result).to be_invalid
      expect(result.errors).to eq(base: [ :not_late_cancellation ])
    end
  end

  it "rejects a second removal" do
    described_class.call(actor: trainer, booking: booking)

    expect(described_class.call(actor: trainer, booking: booking).errors).to eq(base: [ :not_late_cancellation ])
  end
end
