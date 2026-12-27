require "rails_helper"

RSpec.describe Booking do
  let!(:trainer) { create(:trainer) }
  let!(:client) { create(:completed_client, trainer: trainer) }
  let!(:other_client) { create(:completed_client, trainer: trainer) }
  let(:start) { Time.utc(2030, 1, 7, 9, 0) }

  def booking(**attrs)
    build(:booking, trainer: trainer, client: client, created_by: client, starts_at: start, ends_at: start + 60.minutes, **attrs)
  end

  it "has valid factories for every state" do
    expect(build(:booking)).to be_valid
    expect(build(:cancelled_booking)).to be_valid
    expect(build(:late_cancelled_booking)).to be_valid
  end

  it "defaults to confirmed without a marker and computes the end" do
    id = described_class.connection.insert(
      "INSERT INTO bookings (trainer_id, client_id, created_by_id, starts_at, ends_at, created_at, updated_at) " \
      "VALUES (#{trainer.id}, #{client.id}, #{client.id}, '#{start.iso8601}', '#{(start + 60.minutes).iso8601}', now(), now())"
    )
    saved = described_class.find(id)
    expect(saved).to be_confirmed
    expect(saved.late_cancellation).to be(false)
    expect(saved.ends_at).to eq(start + 60.minutes)
  end

  it "has cancelled factories with and without the marker" do
    expect(create(:cancelled_booking)).to be_cancelled
    expect(create(:cancelled_booking).late_cancellation).to be(false)
    expect(create(:late_cancelled_booking).late_cancellation).to be(true)
  end

  it "validates roles of participants" do
    expect(build(:booking, trainer: create(:completed_client))).not_to be_valid
    expect(build(:booking, client: create(:trainer))).not_to be_valid
  end

  describe "database constraints" do
    it "rejects a trainer booking themselves" do
      b = booking(client: trainer, created_by: trainer)
      violate_constraint("bookings_trainer_not_client") { b.save!(validate: false) }
    end

    it "rejects an unknown status" do
      violate_constraint("bookings_status_check") { booking(status: "pending").save!(validate: false) }
    end

    it "requires a 60-minute duration" do
      b = booking.tap(&:save!)
      violate_constraint("bookings_sixty_minutes") { b.update_columns(ends_at: start + 30.minutes) }
      violate_constraint("bookings_sixty_minutes") { b.update_columns(ends_at: start + 90.minutes) }
    end

    it "requires the creator to be the trainer or the client" do
      violate_constraint("bookings_created_by_participant") { booking(created_by: other_client).save!(validate: false) }
      expect { booking(created_by: trainer).save! }.not_to raise_error
    end

    it "requires the canceller to be the trainer or the client" do
      violate_constraint("bookings_cancelled_by_participant") { booking(status: "cancelled", cancelled_at: start - 1.day, cancelled_by: other_client).save!(validate: false) }
    end

    it "keeps confirmed bookings free of cancellation data" do
      violate_constraint("bookings_confirmed_state") { booking(cancelled_at: Time.current).save!(validate: false) }
      violate_constraint("bookings_confirmed_state") { booking(cancelled_by: client).save!(validate: false) }
      violate_constraint("bookings_confirmed_state") { booking(late_cancellation: true).save!(validate: false) }
    end

    it "requires cancellation time and actor on cancelled bookings" do
      violate_constraint("bookings_cancelled_state") { booking(status: "cancelled", cancelled_by: client).save!(validate: false) }
      violate_constraint("bookings_cancelled_state") { booking(status: "cancelled", cancelled_at: Time.current).save!(validate: false) }
    end

    it "allows the marker only on client cancellations" do
      violate_constraint("bookings_late_cancellation_state") { booking(status: "cancelled", cancelled_at: Time.current, cancelled_by: trainer, late_cancellation: true).save!(validate: false) }
      expect { booking(status: "cancelled", cancelled_at: Time.current, cancelled_by: client, late_cancellation: true).save! }
        .not_to raise_error
    end

    it "restricts deleting users referenced by bookings" do
      booking.save!
      reject_with(ActiveRecord::StatementInvalid, /RestrictViolation/) { client.delete }
      reject_with(ActiveRecord::StatementInvalid, /RestrictViolation/) { trainer.delete }
    end
  end

  describe "overlap protection" do
    before { booking.save! }

    def at(minutes, **attrs)
      booking(client: other_client, created_by: other_client, starts_at: start + minutes.minutes, **attrs)
    end

    it "rejects the same start and partial overlaps in both directions" do
      violate_constraint("bookings_no_overlap") { at(0).save! }
      violate_constraint("bookings_no_overlap") { at(30).save! }
      violate_constraint("bookings_no_overlap") { at(-30).save! }
      violate_constraint("bookings_no_overlap") { at(59).save! }
      violate_constraint("bookings_no_overlap") { at(-59).save! }
    end

    it "allows adjacent bookings" do
      expect { at(60).save! }.not_to raise_error
      expect { at(-60).save! }.not_to raise_error
    end

    it "does not block when the existing booking is cancelled" do
      described_class.first.update!(status: "cancelled", cancelled_at: Time.current, cancelled_by: client)
      expect { at(0).save! }.not_to raise_error
    end

    it "does not block when the new booking is cancelled" do
      expect { at(0, status: "cancelled", cancelled_at: Time.current, cancelled_by: other_client).save! }.not_to raise_error
    end

    it "rejects reverting a cancelled booking onto a taken time" do
      cancelled = at(0, status: "cancelled", cancelled_at: Time.current, cancelled_by: other_client)
      cancelled.save!
      violate_constraint("bookings_no_overlap") do
        cancelled.update_columns(status: "confirmed", cancelled_at: nil, cancelled_by_id: nil)
      end
    end

    it "allows the same time for another trainer" do
      other_trainer = create(:trainer)
      other = create(:completed_client, trainer: other_trainer)
      expect { create(:booking, trainer: other_trainer, client: other, starts_at: start) }.not_to raise_error
    end
  end
end
