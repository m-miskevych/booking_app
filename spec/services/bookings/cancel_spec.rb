require "rails_helper"

# SPEC 6.1, 11.1, 14.1, 15.1, 18.1, 18.2 (cancellation); DESIGN.md 7.4.
RSpec.describe Bookings::Cancel do
  let(:trainer) { create(:trainer) }
  let(:client) { create(:completed_client, trainer: trainer) }
  let(:date) { "2030-01-07" }
  let!(:booking) { booking_for(trainer, date, "10:00", client: client, created_by: trainer) }

  def cancel(actor, acknowledged: false, record: booking)
    described_class.call(actor: actor, booking: record, late_cancellation_acknowledged: acknowledged)
  end

  describe "a trainer cancellation (SPEC 6.1, 15.1)" do
    it "cancels with any notice and no marker, recording the trainer" do
      travel_to local(date, "09:59")
      result = cancel(trainer)

      expect(result).to be_success
      expect(booking.reload).to have_attributes(status: "cancelled", cancelled_by_id: trainer.id, late_cancellation: false,
        cancelled_at: Time.current)
      expect(booking.starts_at).to eq(local(date, "10:00"))
    end

    it "cancels a client-created booking and never needs the warning" do
      own = booking_for(trainer, date, "12:00", client: client, created_by: client)
      travel_to local(date, "11:00")

      expect(cancel(trainer, record: own)).to be_success
      expect(own.reload).to have_attributes(late_cancellation: false, cancelled_by_id: trainer.id)
    end

    it "rejects the exact start and later and leaves the booking unchanged (SPEC 18.2)" do
      [ local(date, "10:00"), local(date, "10:30") ].each do |moment|
        travel_to moment
        result = cancel(trainer)

        expect(result).to be_invalid
        expect(result.errors).to eq(base: [ :start_in_past ])
      end
      expect(booking.reload).to have_attributes(status: "confirmed", cancelled_at: nil, cancelled_by_id: nil)
    end

    it "rejects a second cancellation and keeps the first one" do
      travel_to local("2030-01-01", "12:00")
      cancel(trainer)
      cancelled_at = booking.reload.cancelled_at
      travel_to local("2030-01-02", "12:00")

      result = cancel(trainer)
      expect(result).to be_invalid
      expect(result.errors).to eq(base: [ :already_cancelled ])
      expect(booking.reload.cancelled_at).to eq(cancelled_at)
    end
  end

  describe "a client cancellation (SPEC 11.1, 15.1)" do
    it "sets no marker at exactly 12 hours" do
      travel_to local(date, "10:00") - 12.hours
      result = cancel(client)

      expect(result).to be_success
      expect(booking.reload).to have_attributes(status: "cancelled", cancelled_by_id: client.id, late_cancellation: false)
    end

    it "asks for acknowledgement at 12 hours minus one second and changes nothing" do
      travel_to local(date, "10:00") - 12.hours + 1.second
      result = cancel(client)

      expect(result).to be_confirmation_required
      expect(result.warning).to eq(:late_cancellation)
      expect(booking.reload).to have_attributes(status: "confirmed", late_cancellation: false, cancelled_at: nil)
    end

    it "sets the marker on a booking created by the trainer once acknowledged" do
      travel_to local(date, "10:00") - 12.hours + 1.second
      result = cancel(client, acknowledged: true)

      expect(result).to be_success
      expect(booking.reload).to have_attributes(status: "cancelled", late_cancellation: true, cancelled_by_id: client.id)
    end

    it "sets the marker one second before the start and rejects the exact start" do
      travel_to local(date, "10:00") - 1.second
      expect(cancel(client, acknowledged: true)).to be_success
      expect(booking.reload.late_cancellation).to be(true)

      other = booking_for(trainer, date, "12:00", client: client)
      travel_to local(date, "12:00")
      expect(cancel(client, acknowledged: true, record: other).errors).to eq(base: [ :start_in_past ])
      expect(other.reload.status).to eq("confirmed")
    end

    it "does not set the marker for an acknowledgement when 12 hours or more remain" do
      travel_to local("2030-01-01", "12:00")
      cancel(client, acknowledged: true)

      expect(booking.reload).to have_attributes(status: "cancelled", late_cancellation: false)
    end

    it "rejects a repeated cancellation of a marked booking and keeps the marker" do
      travel_to local(date, "09:00")
      cancel(client, acknowledged: true)

      expect(cancel(client, acknowledged: true).errors).to eq(base: [ :already_cancelled ])
      expect(booking.reload.late_cancellation).to be(true)
    end

    it "does not record any amount or payment" do
      expect(Booking.column_names).not_to include("amount", "fee", "price", "paid")
    end
  end

  it "rejects someone who is neither the trainer nor the client of the booking" do
    travel_to local("2030-01-01", "12:00")
    [ create(:trainer), create(:completed_client, trainer: trainer) ].each do |stranger|
      result = cancel(stranger)
      expect(result).to be_invalid
      expect(result.errors).to eq(base: [ :not_participant ])
    end
    expect(booking.reload.status).to eq("confirmed")
  end

  describe "releasing the time (SPEC 14.1, 18.1)" do
    before do
      travel_to local("2030-01-01", "12:00")
      range_for(trainer, date, "08:00", "15:00")
    end

    it "offers the time again within availability, also after a marked cancellation, and keeps the record" do
      expect(spans(Availability::AvailableSlots.call(client: client, date: Date.parse(date)))).not_to include("10:00-11:00")
      cancel(trainer)

      expect(spans(Availability::AvailableSlots.call(client: client, date: Date.parse(date)))).to include("10:00-11:00")
      rebooked = Bookings::Create.call(actor: client, date: date, start_time: "10:00")

      expect(rebooked).to be_success
      expect(rebooked.record.id).not_to eq(booking.id)
      expect(booking.reload).to have_attributes(status: "cancelled", starts_at: local(date, "10:00"))
      expect(Booking.where(client_id: client.id).count).to eq(2)
    end

    it "does not create availability for a booking made outside availability" do
      outside = booking_for(trainer, date, "20:00", client: client, created_by: trainer)
      cancel(trainer, record: outside)

      expect(spans(Availability::AvailableSlots.call(client: client, date: Date.parse(date)))).not_to include("20:00-21:00")
      expect(AvailabilityRange.where(trainer_id: trainer.id).count).to eq(1)
    end

    it "does not block time for a late-marked cancellation (SPEC 14.1)" do
      travel_to local(date, "09:00")
      cancel(client, acknowledged: true)

      expect(booking.reload.late_cancellation).to be(true)
      expect(Booking.confirmed.where(trainer_id: trainer.id)).to be_empty
      expect(Bookings::Create.call(actor: trainer, client_id: client.id, date: date, start_time: "10:00")).to be_success
    end
  end
end
