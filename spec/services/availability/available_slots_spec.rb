require "rails_helper"

RSpec.describe Availability::AvailableSlots do
  let(:trainer) { create(:trainer) }
  let(:client) { create(:completed_client, trainer: trainer) }
  let(:date) { "2030-01-07" }

  before { travel_to local("2030-01-01", "12:00") }

  def slots(day = date, for_client: client) = spans(described_class.call(client: for_client, date: day))

  it "offers hourly sessions every 30 minutes inside the range (SPEC 8.1)" do
    range_for(trainer, date, "08:00", "10:30")
    expect(slots).to eq(%w[08:00-09:00 08:30-09:30 09:00-10:00 09:30-10:30])
  end

  it "returns nothing when there is no availability or the range is shorter than a session" do
    expect(slots).to eq([])
    range_for(trainer, date, "08:00", "08:30")
    expect(slots).to eq([])
  end

  it "treats adjacent ranges as continuous (11:30-12:30 across 08-12 and 12-15)" do
    range_for(trainer, date, "08:00", "12:00")
    range_for(trainer, date, "12:00", "15:00")
    result = slots
    expect(result).to include("11:30-12:30", "11:00-12:00", "12:00-13:00")
    expect(result.first).to eq("08:00-09:00")
    expect(result.last).to eq("14:00-15:00")
  end

  it "does not join ranges with a gap" do
    range_for(trainer, date, "08:00", "09:30")
    range_for(trainer, date, "10:00", "11:00")
    expect(slots).to eq(%w[08:00-09:00 08:30-09:30 10:00-11:00])
  end

  it "does not offer times blocked by confirmed bookings, including adjacent-edge cases" do
    range_for(trainer, date, "08:00", "13:00")
    booking_for(trainer, date, "10:00")
    expect(slots).to eq(%w[08:00-09:00 08:30-09:30 09:00-10:00 11:00-12:00 11:30-12:30 12:00-13:00])
  end

  it "is blocked by a trainer booking outside availability that overlaps the range" do
    range_for(trainer, date, "08:00", "10:00")
    booking_for(trainer, date, "07:30")
    expect(slots).to eq(%w[08:30-09:30 09:00-10:00])
  end

  it "offers released time again after a cancellation, also one with the late marker (SPEC 14.1)" do
    range_for(trainer, date, "08:00", "10:00")
    create(:late_cancelled_booking, trainer: trainer, starts_at: local(date, "08:00"))
    expect(slots).to include("08:00-09:00", "09:00-10:00")
  end

  it "does not offer time of a cancelled out-of-availability booking" do
    create(:cancelled_booking, trainer: trainer, starts_at: local(date, "08:00"))
    expect(slots).to eq([])
  end

  it "ignores bookings of other trainers and shows only the own trainer's ranges" do
    other = create(:trainer)
    range_for(other, date, "08:00", "12:00")
    range_for(trainer, date, "14:00", "15:00")
    booking_for(other, date, "14:00")
    expect(slots).to eq(%w[14:00-15:00])
  end

  it "requires at least 6 hours of real notice: exactly 6 h is offered, 6 h - 1 s is not" do
    range_for(trainer, date, "08:00", "12:00")
    travel_to local(date, "02:00") do
      expect(slots).to eq(%w[08:00-09:00 08:30-09:30 09:00-10:00 09:30-10:30 10:00-11:00 10:30-11:30 11:00-12:00])
    end
    travel_to local(date, "02:00") + 1.second do
      expect(slots.first).to eq("08:30-09:30")
    end
    travel_to local(date, "06:00") do
      expect(slots).to eq(%w[])
    end
  end

  it "never offers a start in the past" do
    range_for(trainer, date, "08:00", "12:00")
    travel_to local(date, "09:00") { expect(slots).to eq([]) }
  end

  it "returns nothing for a client who cannot be booked" do
    range_for(trainer, date, "08:00", "12:00")
    expect(slots(for_client: create(:deactivated_client, trainer: trainer))).to eq([])
    expect(slots(for_client: create(:incomplete_client, trainer: trainer))).to eq([])
  end

  it "accepts a date string or a Date" do
    range_for(trainer, date, "08:00", "09:00")
    expect(spans(described_class.call(client: client, date: Date.new(2030, 1, 7)))).to eq(%w[08:00-09:00])
  end

  it "uses only the starts that are on the requested local date" do
    range_for(trainer, date, "22:30", "23:30")
    expect(slots).to eq(%w[22:30-23:30])
    expect(slots("2030-01-08")).to eq([])
  end

  describe "DST changes" do
    it "offers times across the spring change by real elapsed time, skipping non-existent local starts" do
      range_for(trainer, "2030-03-31", "01:00", "04:00")
      # 01:00 CET .. 04:00 CEST is two real hours (00:00Z-02:00Z); local 02:xx never occurs.
      expect(slots("2030-03-31")).to eq(%w[01:00-03:00 01:30-03:30 03:00-04:00])
    end

    it "skips ambiguous local starts in the autumn overlap" do
      range_for(trainer, "2030-10-27", "01:00", "04:00")
      # Real range 23:00Z..03:00Z (4 h). Starts at 02:00 and 02:30 local occur twice and are skipped.
      expect(slots("2030-10-27")).to eq(%w[01:00-02:00 01:30-02:30 03:00-04:00])
    end

    it "applies the 6 hour rule in real time across a time change" do
      range_for(trainer, "2030-03-31", "08:00", "09:00")
      travel_to local("2030-03-31", "08:00") - 6.hours + 1.hour do # 03:00 CEST is 5 real hours before 08:00
        expect(slots("2030-03-31")).to eq([])
      end
      travel_to Time.utc(2030, 3, 31, 0, 0) do # 6 h before 08:00 CEST (06:00Z)
        expect(slots("2030-03-31")).to eq(%w[08:00-09:00])
      end
    end
  end
end
