require "rails_helper"

RSpec.describe Invitations::Send do
  let(:trainer) { create(:trainer, name: "Tomáš Tréner") }
  let(:client) { create(:incomplete_client, trainer: trainer, name: "Eva Nováková", email: "eva@example.com") }

  def call(target = client, actor: trainer) = described_class.call(actor: actor, client: target)

  before { ActionMailer::Base.deliveries.clear }

  it "sends one email to the client's current address with a devise_invitable token (SPEC 2.2)" do
    freeze_time do
      expect(call).to be_success

      mail = ActionMailer::Base.deliveries.last
      expect(ActionMailer::Base.deliveries.size).to eq(1)
      expect(mail.to).to eq([ "eva@example.com" ])
      client.reload
      expect(client.invitation_sent_at).to eq(Time.current)
      expect(client.invitation_created_at).to eq(Time.current)
      expect(client.invitation_state).to eq(:valid)
      expect(client.invitation_expires_at).to eq(3.days.from_now)
      expect(client.invited_by).to eq(trainer)
    end
  end

  it "stores only a digest of the token" do
    token = invite_and_get_token(client)

    expect(token).to be_present
    expect(client.reload.invitation_token).not_to eq(token)
    expect(Invitations::Accept.find_client(token)).to eq(client)
  end

  it "does not complete the account and sets no password" do
    call

    client.reload
    expect(client).not_to be_completed
    expect(client.encrypted_password).to eq("")
    expect(client).not_to be_can_log_in
  end

  it "refuses an inactive client" do
    client.update!(active: false)

    result = call

    expect(result).to be_invalid
    expect(result.errors).to eq(base: [ :client_inactive ])
    expect(ActionMailer::Base.deliveries).to be_empty
  end

  it "refuses a completed client" do
    completed = create(:completed_client, trainer: trainer)

    expect(call(completed).errors).to eq(base: [ :already_completed ])
  end

  it "refuses while the invitation is still valid and allows it again at exactly 3 days (SPEC 2.3)" do
    freeze_time do
      call
      expect(call.errors).to eq(base: [ :invitation_still_valid ])
      expect(ActionMailer::Base.deliveries.size).to eq(1)

      travel 3.days - 1.second
      expect(call.errors).to eq(base: [ :invitation_still_valid ])

      travel 1.second
      expect(call).to be_success
    end
  end

  it "resends an expired invitation: new token, new 3 days, same record and email (SPEC 2.3)" do
    old_token = nil
    travel_to(4.days.ago) { old_token = invite_and_get_token(client) }
    expect(client.reload.invitation_state).to eq(:expired)
    count = User.count

    new_token = invite_and_get_token(client)

    expect(User.count).to eq(count)
    expect(ActionMailer::Base.deliveries.last.to).to eq([ "eva@example.com" ])
    expect(new_token).not_to eq(old_token)
    expect(Invitations::Accept.find_client(old_token)).to be_nil
    expect(Invitations::Accept.find_client(new_token)).to eq(client)
    expect(client.reload.invitation_expires_at).to be_within(5.seconds).of(3.days.from_now)
  end

  it "sends to the current email after the trainer changed it" do
    travel_to(4.days.ago) { invite_and_get_token(client) }
    Clients::Update.call(actor: trainer, client: client, name: client.name, email: "novy@example.com")

    invite_and_get_token(client)

    expect(ActionMailer::Base.deliveries.last.to).to eq([ "novy@example.com" ])
  end

  it "rolls back token and timestamps when delivery fails (5.3, 7.10)" do
    result = with_failing_smtp { call }

    expect(result).to be_invalid
    expect(result.errors).to eq(base: [ :email_delivery_failed ])
    expect(client.reload).to have_attributes(invitation_token: nil, invitation_created_at: nil, invitation_sent_at: nil)
    expect(client.invitation_state).to eq(:not_sent)
  end

  it "treats an OpenSSL::SSL::SSLError as a delivery failure and keeps the state (7.10)" do
    travel_to(4.days.ago) { invite_and_get_token(client) }
    before_state = client.reload.attributes.slice("invitation_token", "invitation_sent_at", "invitation_created_at")
    allow_any_instance_of(Mail::Message).to receive(:deliver).and_raise(OpenSSL::SSL::SSLError)
    allow_any_instance_of(ActionMailer::MessageDelivery).to receive(:deliver_now).and_raise(OpenSSL::SSL::SSLError)

    result = call

    expect(result).to be_invalid
    expect(result.errors).to eq(base: [ :email_delivery_failed ])
    expect(client.reload.attributes.slice("invitation_token", "invitation_sent_at", "invitation_created_at")).to eq(before_state)
  end

  it "keeps the previous state of an expired invitation when delivery fails" do
    travel_to(4.days.ago) { invite_and_get_token(client) }
    before_state = client.reload.attributes.slice("invitation_token", "invitation_sent_at", "invitation_created_at")

    with_failing_smtp { call }

    expect(client.reload.attributes.slice("invitation_token", "invitation_sent_at", "invitation_created_at")).to eq(before_state)
    expect(client.invitation_state).to eq(:expired)
  end

  it "does not log the token on failure" do
    io = StringIO.new
    logger = ActiveSupport::Logger.new(io)
    Rails.logger.broadcast_to(logger)
    with_failing_smtp { call }
    Rails.logger.stop_broadcasting_to(logger)

    expect(io.string).to include("Invitation email could not be sent")
    expect(io.string).not_to match(/invitation_token=/)
  end

  it "does not send for another trainer's client" do
    foreign = create(:incomplete_client)

    expect { call(foreign) }.to raise_error(ActiveRecord::RecordNotFound)
    expect(ActionMailer::Base.deliveries).to be_empty
  end
end
