require "rails_helper"
require "rake"

RSpec.describe "demo:seed" do
  before(:all) do
    Rails.application.load_tasks unless Rake::Task.task_defined?("demo:seed")
  end

  around do |example|
    original = $stdout
    $stdout = StringIO.new
    example.run
  ensure
    $stdout = original
  end

  it "creates the demo data once, without email, and is idempotent" do
    expect { DemoSeed.call }.not_to change { ActionMailer::Base.deliveries.size }
    counts = [ User.count, AvailabilityRange.count, Booking.count ]

    expect { DemoSeed.call }.not_to change { [ User.count, AvailabilityRange.count, Booking.count ] }

    trainer = User.find_by!(email: "trener@example.com")
    clients = trainer.clients
    expect(counts).to eq([ 6, 7, 5 ])
    expect(clients.bookable.count).to eq(3)
    expect(clients.where(invitation_accepted_at: nil).count).to eq(1)
    expect(clients.where(active: false).count).to eq(1)
    expect(trainer.availability_ranges.count).to eq(7)
    expect(Booking.confirmed.count).to eq(3)
    expect(Booking.cancelled.where(late_cancellation: true).count).to eq(1)
    expect(Booking.cancelled.where(late_cancellation: false).count).to eq(1)
    expect(User.all).to all(satisfy { |u| u.client? && !u.completed? || u.valid_password?("Heslo-Demo-2026") })
  end

  it "marks only a client cancellation less than 12 hours before the start of a past training as late" do
    DemoSeed.call

    booking = Booking.find_by!(late_cancellation: true)
    expect(booking.status).to eq("cancelled")
    expect(booking.cancelled_by_id).to eq(booking.client_id)
    expect(booking.starts_at).to be < Time.current
    expect(booking.starts_at - booking.cancelled_at).to be_between(0, 12.hours).exclusive
  end

  it "survives re-runs on later days without errors or new data" do
    DemoSeed.call
    counts = -> { [ User.count, AvailabilityRange.count, Booking.count, Booking.confirmed.count ] }
    expected = counts.call

    [ 1, 2, 4, 9 ].each do |days|
      travel(days.days) do
        expect { DemoSeed.call }.not_to raise_error
        expect(counts.call).to eq(expected)
      end
    end
  end

  it "refuses to run outside development" do
    expect { Rake::Task["demo:seed"].execute }.to raise_error(SystemExit)
  end
end
