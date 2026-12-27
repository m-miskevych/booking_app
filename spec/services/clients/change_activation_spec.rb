require "rails_helper"

RSpec.describe Clients::ChangeActivation do
  let(:trainer) { create(:trainer) }

  def call(client, active, actor: trainer)
    described_class.call(actor: actor, client: client, active: active)
  end

  it "deactivates a client without future confirmed bookings (SPEC 6A.1)" do
    client = create(:completed_client, trainer: trainer)
    create(:booking, trainer: trainer, client: client, starts_at: 2.days.ago)
    create(:cancelled_booking, trainer: trainer, client: client, starts_at: 2.days.from_now)

    result = call(client, false)

    expect(result).to be_success
    expect(client.reload).not_to be_active
    expect(client).not_to be_can_log_in
    expect(client).not_to be_can_be_booked
  end

  it "blocks deactivation with the list of future confirmed bookings and cancels nothing" do
    client = create(:completed_client, trainer: trainer)
    later = create(:booking, trainer: trainer, client: client, starts_at: 5.days.from_now.beginning_of_hour)
    sooner = create(:booking, trainer: trainer, client: client, starts_at: 2.days.from_now.beginning_of_hour)

    result = call(client, false)

    expect(result).to be_blocked
    expect(result.affected_bookings).to eq([ sooner, later ])
    expect(client.reload).to be_active
    expect([ sooner, later ].map { |b| b.reload.status }).to all(eq("confirmed"))
  end

  it "blocks when a session is still in the future by one second and allows it when it started" do
    client = create(:completed_client, trainer: trainer)
    freeze_time do
      create(:booking, trainer: trainer, client: client, starts_at: Time.current + 1.second)
      expect(call(client, false)).to be_blocked
      travel 2.seconds
      expect(call(client, false)).to be_success
    end
  end

  it "reactivates a completed client who can log in again with the old password (SPEC 6A.2)" do
    client = create(:deactivated_client, trainer: trainer)

    expect(call(client, true)).to be_success

    client.reload
    expect(client).to be_active
    expect(client).to be_can_log_in
    expect(client.valid_password?("Heslo-12345678")).to be(true)
    expect(client).to be_can_be_booked
  end

  it "reactivating an incomplete client leaves the invitation and bookings unchanged" do
    client = create(:incomplete_client, trainer: trainer, active: false)
    client.update_columns(invitation_token: "digest", invitation_created_at: 2.days.ago, invitation_sent_at: 2.days.ago)
    sent_at = client.reload.invitation_sent_at
    booking = create(:cancelled_booking, trainer: trainer, client: client)

    call(client, true)

    client.reload
    expect(client).to be_active
    expect(client).not_to be_can_log_in
    expect(client.invitation_sent_at).to eq(sent_at)
    expect(client.invitation_expires_at).to eq(sent_at + 3.days)
    expect(booking.reload).to be_cancelled
  end

  it "does not touch another trainer's client" do
    foreign = create(:completed_client)

    expect { call(foreign, false) }.to raise_error(ActiveRecord::RecordNotFound)
    expect(foreign.reload).to be_active
  end
end
