require "rails_helper"

RSpec.describe Availability::Remove do
  let(:trainer) { create(:trainer) }
  let(:date) { "2030-01-07" }
  let!(:range) { range_for(trainer, date, "08:00", "19:00") }

  before { travel_to local("2030-01-01", "12:00") }

  def call(start_time: nil, end_time: nil, actor: trainer, target: range)
    described_class.call(actor: actor, range: target, start_time: start_time, end_time: end_time)
  end

  def all_times = trainer.availability_ranges.order(:starts_at).map { |r| [ r.starts_at, r.ends_at ].map { |t| t.in_time_zone.strftime("%H:%M") }.join("-") }

  it "removes a whole future range (SPEC 3.3)" do
    expect(call).to be_success
    expect(AvailabilityRange.count).to eq(0)
  end

  it "splits the range when an inner part is removed" do
    result = call(start_time: "12:00", end_time: "13:00")
    expect(result).to be_success
    expect(all_times).to eq(%w[08:00-12:00 13:00-19:00])
  end

  it "shortens the range when the beginning or the end is removed" do
    expect(call(start_time: "08:00", end_time: "09:30")).to be_success
    expect(all_times).to eq(%w[09:30-19:00])
    expect(call(start_time: "18:00", end_time: "19:00")).to be_success
    expect(all_times).to eq(%w[09:30-18:00])
  end

  it "treats a part equal to the whole range as removing the whole range" do
    expect(call(start_time: "08:00", end_time: "19:00")).to be_success
    expect(AvailabilityRange.count).to eq(0)
  end

  it "does not remove the whole range when a part is requested without times" do
    expect(call(start_time: "", end_time: "").errors).to eq(start_time: [ :blank ], end_time: [ :blank ])
    expect(call(start_time: "", end_time: "13:00").errors).to eq(start_time: [ :blank ])
    expect(call(start_time: "12:00", end_time: "").errors).to eq(end_time: [ :blank ])
    expect(AvailabilityRange.count).to eq(1)
  end

  it "validates the part: both given, half hours, inside the range, in order" do
    expect(call(start_time: "12:00").errors).to eq(end_time: [ :blank ])
    expect(call(end_time: "12:00").errors).to eq(start_time: [ :blank ])
    expect(call(start_time: "12:10", end_time: "13:00").errors).to eq(start_time: [ :not_half_hour ])
    expect(call(start_time: "13:00", end_time: "12:00").errors).to eq(end_time: [ :end_not_after_start ])
    expect(call(start_time: "07:00", end_time: "09:00").errors).to eq(start_time: [ :outside_range ])
    expect(call(start_time: "18:00", end_time: "20:00").errors).to eq(end_time: [ :outside_range ])
    expect(call(start_time: "xx", end_time: "12:00").errors).to eq(start_time: [ :invalid_time ])
    expect(all_times).to eq(%w[08:00-19:00])
  end

  it "blocks removal over a future booking, listing it and changing nothing" do
    booking = booking_for(trainer, date, "12:30")
    result = call(start_time: "12:00", end_time: "13:00")
    expect(result).to be_blocked
    expect(result.errors).to eq(base: [ :bookings_affected ])
    expect(result.affected_bookings).to eq([ booking ])
    expect(all_times).to eq(%w[08:00-19:00])
    expect(call).to be_blocked
    expect(booking.reload).to be_confirmed
  end

  it "allows removal next to a booking and ignores cancelled bookings" do
    booking_for(trainer, date, "12:00")
    create(:cancelled_booking, trainer: trainer, starts_at: local(date, "14:00"))
    expect(call(start_time: "13:00", end_time: "15:00")).to be_success
    expect(call(start_time: "08:00", end_time: "12:00")).to be_success
  end

  context "when the range is in progress" do
    before { travel_to local(date, "10:00") }

    it "does not allow removing the whole range" do
      result = call
      expect(result).to be_invalid
      expect(result.errors).to eq(base: [ :start_locked ])
    end

    it "removes only the future part and keeps the original start" do
      expect(call(start_time: "09:00", end_time: "10:00").errors).to eq(start_time: [ :start_in_past ])
      expect(call(start_time: "08:00", end_time: "19:00").errors).to eq(base: [ :start_locked ])
      expect(call(start_time: "10:00", end_time: "11:00")).to be_success
      expect(all_times).to eq(%w[08:00-10:00 11:00-19:00])
    end

    it "is blocked by a session in progress inside the removed part" do
      booking_for(trainer, date, "09:30")
      result = call(start_time: "10:00", end_time: "11:00")
      expect(result.errors).to eq(base: [ :session_in_progress ])
      expect(result.affected_bookings.size).to eq(1)
    end
  end

  it "rejects an elapsed range, exactly when it ends" do
    travel_to local(date, "19:00") do
      expect(call.errors).to eq(base: [ :elapsed ])
      expect(call(start_time: "18:00", end_time: "19:00").errors).to eq(base: [ :elapsed ])
    end
    expect(AvailabilityRange.count).to eq(1)
  end

  it "cannot remove another trainer's range" do
    expect { call(actor: create(:trainer)) }.to raise_error(ActiveRecord::RecordNotFound)
    expect(AvailabilityRange.count).to eq(1)
  end
end
