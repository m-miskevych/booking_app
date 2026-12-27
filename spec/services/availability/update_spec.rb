require "rails_helper"

RSpec.describe Availability::Update do
  let(:trainer) { create(:trainer) }
  let(:date) { "2030-01-07" }
  let!(:range) { range_for(trainer, date, "08:00", "12:00") }

  before { travel_to local("2030-01-01", "12:00") }

  def call(start_time:, end_time:, actor: trainer, target: range)
    described_class.call(actor: actor, range: target, start_time: start_time, end_time: end_time)
  end

  def times(record) = [ record.reload.starts_at, record.ends_at ].map { |t| t.in_time_zone.strftime("%H:%M") }

  it "changes the start and end of a future range (SPEC 3.2)" do
    expect(call(start_time: "09:00", end_time: "13:30")).to be_success
    expect(times(range)).to eq(%w[09:00 13:30])
  end

  it "applies the rules of a new range: order, half hours, required, overlap, adjacency" do
    other = range_for(trainer, date, "14:00", "16:00")
    expect(call(start_time: "09:00", end_time: "09:00").errors).to eq(end_time: [ :end_not_after_start ])
    expect(call(start_time: "09:10", end_time: "11:00").errors).to eq(start_time: [ :not_half_hour ])
    expect(call(start_time: "", end_time: nil).errors).to eq(start_time: [ :blank ], end_time: [ :blank ])
    expect(call(start_time: "08:00", end_time: "14:30").errors).to eq(base: [ :overlap ])
    expect(call(start_time: "08:00", end_time: "14:00")).to be_success
    expect(times(other)).to eq(%w[14:00 16:00])
  end

  it "rejects a start in the past for a future range" do
    travel_to local(date, "07:00") do
      expect(call(start_time: "06:30", end_time: "12:00").errors).to eq(start_time: [ :start_in_past ])
      expect(call(start_time: "07:00", end_time: "12:00")).to be_success
    end
  end

  it "rejects any change of an elapsed range, also exactly when it ends" do
    travel_to local(date, "12:00") do
      result = call(start_time: "08:00", end_time: "13:00")
      expect(result).to be_invalid
      expect(result.errors).to eq(base: [ :elapsed ])
    end
    travel_to local(date, "11:30") do
      expect(call(start_time: "08:00", end_time: "13:00")).to be_success
    end
  end

  context "when the range is in progress" do
    before { travel_to local(date, "10:00") }

    it "requires the original start and allows changing the future end" do
      expect(call(start_time: "09:00", end_time: "12:00").errors).to eq(start_time: [ :start_locked ])
      expect(call(start_time: "08:00", end_time: "14:00")).to be_success
      expect(times(range)).to eq(%w[08:00 14:00])
      expect(call(start_time: "08:00", end_time: "10:30")).to be_success
    end

    it "does not allow an end in the past" do
      expect(call(start_time: "08:00", end_time: "09:30").errors).to eq(end_time: [ :end_in_past ])
    end
  end

  context "with confirmed bookings" do
    it "blocks shortening over a future booking and lists it, changing nothing (SPEC 3.2)" do
      booking = booking_for(trainer, date, "11:00")
      result = call(start_time: "08:00", end_time: "11:30")

      expect(result).to be_blocked
      expect(result.errors).to eq(base: [ :bookings_affected ])
      expect(result.affected_bookings).to eq([ booking ])
      expect(times(range)).to eq(%w[08:00 12:00])
      expect(booking.reload).to be_confirmed
    end

    it "blocks when a booking overlaps a removed beginning, and allows an adjacent one" do
      booking_for(trainer, date, "08:00")
      expect(call(start_time: "08:30", end_time: "12:00")).to be_blocked
      expect(call(start_time: "09:00", end_time: "12:00")).to be_blocked
      booking_for(trainer, date, "07:00")
      expect(call(start_time: "08:00", end_time: "11:00")).to be_success
    end

    it "allows extending and shortening around a booking that stays covered" do
      booking_for(trainer, date, "09:00")
      expect(call(start_time: "08:00", end_time: "10:00")).to be_success
      expect(call(start_time: "08:00", end_time: "15:00")).to be_success
    end

    it "ignores cancelled bookings and other trainers' bookings" do
      create(:cancelled_booking, trainer: trainer, starts_at: local(date, "11:00"))
      other = create(:trainer)
      booking_for(other, date, "11:00")
      expect(call(start_time: "08:00", end_time: "11:00")).to be_success
    end

    it "reports a session in progress that overlaps the removed part" do
      booking_for(trainer, date, "10:00")
      travel_to local(date, "10:30") do
        result = call(start_time: "08:00", end_time: "10:30")
        expect(result).to be_blocked
        expect(result.errors).to eq(base: [ :session_in_progress ])
      end
    end

    it "changes no booking when the update succeeds" do
      booking = booking_for(trainer, date, "09:00")
      expect { call(start_time: "09:00", end_time: "10:00") }.not_to(change { booking.reload.attributes })
    end
  end

  it "cannot change another trainer's range" do
    expect { call(start_time: "09:00", end_time: "10:00", actor: create(:trainer)) }.to raise_error(ActiveRecord::RecordNotFound)
    expect(times(range)).to eq(%w[08:00 12:00])
  end
end
