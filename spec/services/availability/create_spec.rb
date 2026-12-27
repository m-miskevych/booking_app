require "rails_helper"

RSpec.describe Availability::Create do
  let(:trainer) { create(:trainer) }
  let(:date) { "2030-01-07" }

  before { travel_to local("2030-01-01", "12:00") }

  def call(date: self.date, start_time: "08:00", end_time: "12:00", actor: trainer)
    described_class.call(actor: actor, date: date, start_time: start_time, end_time: end_time)
  end

  it "saves a valid range for the date, stored in UTC (SPEC 3.1)" do
    result = call

    expect(result).to be_success
    expect(result.record).to have_attributes(trainer_id: trainer.id, starts_at: Time.utc(2030, 1, 7, 7, 0), ends_at: Time.utc(2030, 1, 7, 11, 0))
  end

  it "allows several ranges per date and adjacent ranges, but only for that date" do
    expect(call(start_time: "08:00", end_time: "12:00")).to be_success
    expect(call(start_time: "12:00", end_time: "15:00")).to be_success
    expect(call(start_time: "16:00", end_time: "19:00")).to be_success
    expect(trainer.availability_ranges.count).to eq(3)
    expect(AvailabilityRange.where("starts_at >= ?", local("2030-01-08", "00:00")).count).to eq(0)
  end

  it "rejects an overlapping range, also one that only shares part of the time" do
    call
    [ %w[11:00 13:00], %w[07:00 09:00], %w[09:00 10:00], %w[07:00 13:00] ].each do |from, to|
      result = call(start_time: from, end_time: to)
      expect(result).to be_invalid
      expect(result.errors).to eq(base: [ :overlap ])
    end
    expect(trainer.availability_ranges.count).to eq(1)
  end

  it "does not let another trainer's ranges block (ranges are per trainer)" do
    range_for(create(:trainer), date, "08:00", "12:00")
    expect(call).to be_success
  end

  it "identifies missing fields" do
    result = call(date: "", start_time: nil, end_time: "")
    expect(result).to be_invalid
    expect(result.errors).to eq(date: [ :blank ], start_time: [ :blank ], end_time: [ :blank ])
    expect(AvailabilityRange.count).to eq(0)
  end

  it "rejects invalid formats and times that are not on a half hour" do
    expect(call(date: "7.1.2030").errors).to eq(date: [ :invalid_date ])
    expect(call(start_time: "8:00").errors).to eq(start_time: [ :invalid_time ])
    expect(call(start_time: "08:15", end_time: "12:45").errors).to eq(start_time: [ :not_half_hour ], end_time: [ :not_half_hour ])
    expect(call(end_time: "24:00").errors).to eq(end_time: [ :invalid_time ])
  end

  it "requires the end to be later than the start" do
    expect(call(start_time: "12:00", end_time: "12:00").errors).to eq(end_time: [ :end_not_after_start ])
    expect(call(start_time: "12:00", end_time: "08:00").errors).to eq(end_time: [ :end_not_after_start ])
  end

  it "allows the latest end at 23:30 and nothing later on the same date" do
    expect(call(start_time: "22:00", end_time: "23:30")).to be_success
    expect(call(start_time: "23:30", end_time: "00:00").errors).to eq(end_time: [ :end_not_after_start ])
  end

  it "rejects a start in the past but allows exactly now" do
    travel_to local(date, "08:00") do
      expect(call(start_time: "07:30", end_time: "09:00").errors).to eq(start_time: [ :start_in_past ])
      expect(call(start_time: "08:00", end_time: "09:00")).to be_success
    end
  end

  it "rejects non-existent and ambiguous local times (DST)" do
    expect(call(date: "2030-03-31", start_time: "02:00", end_time: "03:00").errors).to eq(start_time: [ :nonexistent_time ])
    expect(call(date: "2030-10-27", start_time: "02:30", end_time: "04:00").errors).to eq(start_time: [ :ambiguous_time ])
    expect(call(date: "2030-03-31", start_time: "01:30", end_time: "03:00")).to be_success
  end

  it "is a trainer-only service" do
    expect { call(actor: create(:completed_client, trainer: trainer)) }.to raise_error(ArgumentError)
  end

  it "turns a database overlap violation into an overlap error" do
    allow_any_instance_of(described_class).to receive(:other_ranges_overlapping).and_return(AvailabilityRange.none) # rubocop:disable RSpec/AnyInstance
    call
    result = call(start_time: "09:00", end_time: "10:00")
    expect(result).to be_invalid
    expect(result.errors).to eq(base: [ :overlap ])
    expect(trainer.availability_ranges.count).to eq(1)
  end
end
