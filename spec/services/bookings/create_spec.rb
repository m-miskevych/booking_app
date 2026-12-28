require "rails_helper"

# SPEC 5.1, 9.1, 12.1, 13.1, 18.2 (creation), 6A.1, 6A.2; DESIGN.md 7.3.
RSpec.describe Bookings::Create do
  let(:trainer) { create(:trainer) }
  let(:client) { create(:completed_client, trainer: trainer) }
  let(:date) { "2030-01-07" }
  let(:now) { local("2030-01-01", "12:00") }

  before do
    travel_to now
    range_for(trainer, date, "08:00", "12:00")
    range_for(trainer, date, "12:00", "15:00")
  end

  def as_trainer(time: "10:00", day: date, client_id: client.id, actor: trainer)
    described_class.call(actor: actor, client_id: client_id, date: day, start_time: time)
  end

  def as_client(time: "10:00", day: date, acknowledged: false, actor: client)
    described_class.call(actor: actor, date: day, start_time: time, late_cancellation_acknowledged: acknowledged)
  end

  describe "a trainer booking (SPEC 5.1)" do
    it "creates a confirmed 60-minute booking created by the trainer, with no marker" do
      result = as_trainer
      booking = result.record

      expect(result).to be_success
      expect(booking).to be_persisted
      expect(booking).to have_attributes(trainer_id: trainer.id, client_id: client.id, created_by_id: trainer.id,
        status: "confirmed", late_cancellation: false, cancelled_at: nil, cancelled_by_id: nil)
      expect(booking.starts_at).to eq(local(date, "10:00"))
      expect(booking.ends_at).to eq(local(date, "11:00"))
    end

    it "reports all missing fields and creates nothing" do
      result = described_class.call(actor: trainer, client_id: "", date: "", start_time: nil)

      expect(result).to be_invalid
      expect(result.errors).to eq(client_id: [ :blank ], date: [ :blank ], start_time: [ :blank ])
      expect(Booking.count).to eq(0)
    end

    it "rejects foreign, nonexistent, deactivated and incomplete clients with the same answer" do
      foreign = create(:completed_client)
      deactivated = create(:deactivated_client, trainer: trainer)
      incomplete = create(:incomplete_client, trainer: trainer)

      [ foreign.id, 0, "abc", deactivated.id, incomplete.id, trainer.id ].each do |id|
        result = as_trainer(client_id: id)
        expect(result).to be_invalid
        expect(result.errors).to eq(client_id: [ :client_not_bookable ])
      end
      expect(Booking.count).to eq(0)
    end

    it "books a reactivated client again (SPEC 6A.2)" do
      deactivated = create(:deactivated_client, trainer: trainer)
      expect(as_trainer(client_id: deactivated.id)).to be_invalid

      deactivated.update!(active: true)
      expect(as_trainer(client_id: deactivated.id)).to be_success
    end

    it "accepts a time outside availability and with less than 6 hours notice" do
      travel_to local(date, "09:00")
      expect(as_trainer(time: "09:30")).to be_success # inside availability, 30 minutes notice
      expect(as_trainer(time: "20:00")).to be_success # outside availability
    end

    it "rejects invalid dates and times with the error key" do
      expect(as_trainer(day: "2030-02-30").errors).to eq(date: [ :invalid_date ])
      expect(as_trainer(time: "25:00").errors).to eq(start_time: [ :invalid_time ])
      expect(as_trainer(time: "10:15").errors).to eq(start_time: [ :not_half_hour ])
    end

    it "rejects a non-existent and an ambiguous local time (DST)" do
      expect(as_trainer(day: "2030-03-31", time: "02:30").errors).to eq(start_time: [ :nonexistent_time ])
      expect(as_trainer(day: "2030-10-27", time: "02:30").errors).to eq(start_time: [ :ambiguous_time ])
    end

    it "books a session crossing midnight (23:30-00:30)" do
      booking = as_trainer(time: "23:30").record
      expect(booking.ends_at).to eq(local("2030-01-08", "00:30"))
    end

    it "does not change availability" do
      expect { as_trainer(time: "09:00") }.not_to change { AvailabilityRange.order(:id).pluck(:starts_at, :ends_at) }
    end
  end

  describe "past and exact start (SPEC 18.2)" do
    it "rejects a start in the past and exactly now, and accepts one second later" do
      travel_to local(date, "10:00")

      expect(as_trainer(time: "09:30").errors).to eq(start_time: [ :start_in_past ])
      expect(as_trainer(time: "10:00").errors).to eq(start_time: [ :start_in_past ])
      expect(as_client(time: "10:00").errors).to eq(start_time: [ :start_in_past ])

      travel_to local(date, "10:00") - 1.second
      expect(as_trainer(time: "10:00")).to be_success
    end
  end

  describe "overlaps (SPEC 13.1)" do
    let!(:existing) { create(:booking, trainer: trainer, starts_at: local(date, "10:00")) }

    it "rejects every overlap for both roles with time_taken and creates nothing" do
      %w[09:30 10:00 10:30].each do |time|
        [ as_trainer(time: time), as_client(time: time, acknowledged: true) ].each do |result|
          expect(result).to be_conflict
          expect(result.errors).to eq(base: [ :time_taken ])
        end
      end
      expect(Booking.count).to eq(1)
    end

    it "allows adjacent sessions" do
      expect(as_trainer(time: "09:00")).to be_success
      expect(as_trainer(time: "11:00")).to be_success
    end

    it "ignores cancelled bookings, also with a marker" do
      existing.update!(status: "cancelled", cancelled_at: now, cancelled_by: existing.client, late_cancellation: true)
      expect(as_client(time: "10:00", acknowledged: true)).to be_success
    end

    it "is not blocked by the bookings of another trainer" do
      other = create(:trainer)
      other_client = create(:completed_client, trainer: other)
      create(:booking, trainer: other, client: other_client, starts_at: local(date, "13:00"))
      expect(as_client(time: "13:00", acknowledged: true)).to be_success
    end
  end

  describe "a client booking (SPEC 9.1, 12.1)" do
    it "creates a confirmed booking for the client itself with no marker" do
      result = as_client(time: "10:00")
      booking = result.record

      expect(result).to be_success
      expect(booking).to have_attributes(client_id: client.id, trainer_id: trainer.id, created_by_id: client.id,
        status: "confirmed", late_cancellation: false)
    end

    it "ignores a client_id that a client passes" do
      other = create(:completed_client, trainer: trainer)
      result = described_class.call(actor: client, client_id: other.id, date: date, start_time: "10:00")
      expect(result.record.client_id).to eq(client.id)
    end

    it "requires date and start time but not a client" do
      result = described_class.call(actor: client, date: nil, start_time: "")
      expect(result.errors).to eq(date: [ :blank ], start_time: [ :blank ])
    end

    it "accepts exactly 6 hours notice and rejects 6 hours minus one second" do
      travel_to local(date, "04:00") + 1.second
      result = as_client(time: "10:00", acknowledged: true)
      expect(result).to be_invalid
      expect(result.errors).to eq(start_time: [ :notice_too_short ])

      travel_to local(date, "04:00")
      expect(as_client(time: "10:00", acknowledged: true)).to be_success
    end

    it "requires the whole session inside availability, also across adjacent ranges" do
      expect(as_client(time: "11:30")).to be_success # 11:30-12:30 across 08-12 and 12-15
      expect(as_client(time: "14:30").errors).to eq(base: [ :not_available ]) # ends 15:30
      expect(as_client(time: "07:30").errors).to eq(base: [ :not_available ])
      expect(as_client(time: "14:00")).to be_success
    end

    it "reports a gap between ranges as not available" do
      AvailabilityRange.where(trainer_id: trainer.id).delete_all
      range_for(trainer, date, "08:00", "11:00")
      range_for(trainer, date, "11:30", "15:00")

      result = as_client(time: "10:30")
      expect(result).to be_conflict
      expect(result.errors).to eq(base: [ :not_available ])
    end

    it "rejects a deactivated client and a client that is no longer bookable (SPEC 6A.1)" do
      client.update!(active: false)

      result = as_client
      expect(result).to be_invalid
      expect(result.errors).to eq(base: [ :client_not_bookable ])
      expect(Booking.count).to eq(0)
    end

    it "rejects a client that is active in memory but already deactivated in the database (R2)" do
      stale_actor = User.find(client.id)
      expect(stale_actor).to be_active
      client.update!(active: false)

      result = as_client(actor: stale_actor)
      expect(result).to be_invalid
      expect(result.errors).to eq(base: [ :client_not_bookable ])
      expect(Booking.count).to eq(0)
    end

    it "keeps availability untouched" do
      expect { as_client }.not_to change(AvailabilityRange, :count)
    end
  end

  describe "late cancellation warning (SPEC 9.1)" do
    it "requires an acknowledgement below 12 hours and creates nothing without it" do
      travel_to local(date, "00:00")
      result = as_client(time: "11:30")

      expect(result).to be_confirmation_required
      expect(result.warning).to eq(:late_cancellation)
      expect(Booking.count).to eq(0)
    end

    it "does not ask at exactly 12 hours" do
      travel_to local(date, "00:00")
      expect(as_client(time: "12:00")).to be_success
    end

    it "asks at 12 hours minus one second" do
      travel_to local(date, "00:00") + 1.second
      expect(as_client(time: "12:00")).to be_confirmation_required
    end

    it "creates the booking after acknowledgement, without a marker" do
      travel_to local(date, "04:00")
      result = as_client(time: "10:00", acknowledged: true)

      expect(result).to be_success
      expect(result.record.late_cancellation).to be(false)
    end

    it "does not warn a trainer" do
      travel_to local(date, "09:30")
      expect(as_trainer(time: "10:00")).to be_success
    end

    it "treats anything but true as not acknowledged" do
      travel_to local(date, "04:00")
      expect(as_client(time: "10:00", acknowledged: "true")).to be_confirmation_required
    end

    it "checks the other rules before the warning" do
      travel_to local(date, "04:00")
      create(:booking, trainer: trainer, starts_at: local(date, "10:00"))
      expect(as_client(time: "10:00")).to be_conflict
    end
  end

  describe ".preview (booking summary)" do
    it "runs the checks without writing and returns an unsaved booking" do
      result = described_class.preview(actor: client, date: date, start_time: "10:00")

      expect(result).to be_success
      expect(result.record).not_to be_persisted
      expect(result.record.ends_at).to eq(local(date, "11:00"))
      expect(Booking.count).to eq(0)
    end

    it "reports the warning, and a taken or unavailable time" do
      travel_to local(date, "04:00")
      expect(described_class.preview(actor: client, date: date, start_time: "10:00")).to be_confirmation_required
      expect(described_class.preview(actor: client, date: date, start_time: "19:00")).to be_conflict
      expect(Booking.count).to eq(0)
    end
  end

  describe "database guard" do
    it "turns an exclusion violation raised by the insert into a conflict" do
      allow_any_instance_of(described_class).to receive(:overlapping_booking?).and_return(false)
      create(:booking, trainer: trainer, starts_at: local(date, "10:00"))

      result = as_trainer(time: "10:30")
      expect(result).to be_conflict
      expect(result.errors).to eq(base: [ :time_taken ])
    end
  end
end
