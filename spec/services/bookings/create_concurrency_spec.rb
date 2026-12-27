require "rails_helper"

# Two threads with separate database connections (DESIGN.md 8.1, R1, R2; SPEC 13.1, 9.1, 5.1).
RSpec.describe Bookings::Create, "concurrency" do
  self.use_transactional_tests = false

  let(:date) { "2030-01-07" }
  let!(:trainer) { create(:trainer) }
  let!(:client) { create(:completed_client, trainer: trainer) }
  let!(:other_client) { create(:completed_client, trainer: trainer) }
  let!(:range) { range_for(trainer, date, "08:00", "15:00") } # for the booking-only scenarios

  before { travel_to local("2030-01-01", "12:00") }

  after do
    Booking.delete_all
    AvailabilityRange.delete_all
    User.where(role: "client").delete_all
    User.delete_all
  end

  # Runs both blocks at the same moment, each in its own connection.
  def simultaneously(*actions)
    gate = Queue.new
    ready = Queue.new
    threads = actions.map do |action|
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          ready << true
          gate.pop
          action.call
        end
      end
    end
    actions.size.times { ready.pop }
    actions.size.times { gate << true }
    threads.map(&:value)
  end

  def book_as_client(actor, time: "10:00")
    -> { described_class.call(actor: actor, date: date, start_time: time, late_cancellation_acknowledged: true) }
  end

  def book_as_trainer(for_client, time: "10:00")
    -> { described_class.call(actor: trainer, client_id: for_client.id, date: date, start_time: time) }
  end

  it "lets exactly one of two clients win the same time (SPEC 9.1, 13.1)" do
    results = simultaneously(book_as_client(client), book_as_client(other_client))

    expect(results.map(&:status)).to contain_exactly(:success, :conflict)
    expect(results.find(&:conflict?).errors).to eq(base: [ :time_taken ])
    expect(Booking.confirmed.count).to eq(1)
  end

  it "lets exactly one of a trainer and a client booking overlapping times win (SPEC 5.1, 13.1)" do
    results = simultaneously(book_as_trainer(other_client, time: "10:30"), book_as_client(client, time: "10:00"))

    expect(results.map(&:status)).to contain_exactly(:success, :conflict)
    expect(Booking.confirmed.count).to eq(1)
  end

  it "lets both win when the sessions do not overlap" do
    results = simultaneously(book_as_client(client, time: "10:00"), book_as_client(other_client, time: "11:00"))

    expect(results).to all(be_success)
    expect(Booking.confirmed.count).to eq(2)
  end

  it "never lets a booking and the removal of its availability both succeed (R2)" do
    5.times do
      Booking.delete_all
      AvailabilityRange.delete_all
      current = range_for(trainer, date, "08:00", "15:00")
      booking_result, removal_result = simultaneously(
        book_as_client(client),
        -> { Availability::Remove.call(actor: trainer, range: AvailabilityRange.find(current.id)) }
      )

      if booking_result.success?
        expect(removal_result).to be_blocked
        expect(removal_result.affected_bookings.map(&:id)).to eq([ booking_result.record.id ])
        expect(AvailabilityRange.exists?(current.id)).to be(true)
      else
        expect(booking_result).to be_conflict
        expect(booking_result.errors).to eq(base: [ :not_available ])
        expect(removal_result).to be_success
        expect(Booking.count).to eq(0)
      end
    end
  end

  it "never leaves a deactivated client with a future confirmed booking (R2)" do
    5.times do
      Booking.delete_all
      client.update!(active: true)
      booking_result, deactivation_result = simultaneously(
        book_as_trainer(client),
        -> { Clients::ChangeActivation.call(actor: trainer, client: client, active: false) }
      )

      if booking_result.success?
        expect(deactivation_result).to be_blocked
        expect(deactivation_result.affected_bookings.map(&:id)).to eq([ booking_result.record.id ])
        expect(client.reload).to be_active
      else
        expect(booking_result).to be_invalid
        expect(booking_result.errors).to eq(client_id: [ :client_not_bookable ])
        expect(deactivation_result).to be_success
        expect(client.reload).not_to be_active
      end
      expect(Booking.confirmed.where(client_id: client.id).count).to eq(booking_result.success? ? 1 : 0)
    end
  end
end
