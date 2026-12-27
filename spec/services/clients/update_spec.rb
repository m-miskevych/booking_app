require "rails_helper"

RSpec.describe Clients::Update do
  let(:trainer) { create(:trainer) }

  def call(client, **attrs)
    described_class.call(actor: trainer, client: client, name: client.name, email: client.email, **attrs)
  end

  it "changes name and email of an incomplete client (SPEC 2.4)" do
    client = create(:incomplete_client, trainer: trainer)

    result = call(client, name: "Nové Meno", email: "NOVY@example.com")

    expect(result).to be_success
    expect(client.reload).to have_attributes(name: "Nové Meno", email: "novy@example.com", trainer_id: trainer.id)
  end

  it "allows keeping the client's own email" do
    client = create(:incomplete_client, trainer: trainer, email: "same@example.com")

    expect(call(client, name: "Iné Meno")).to be_success
  end

  it "rejects a duplicate email, missing fields and an invalid email" do
    create(:trainer, email: "taken@example.com")
    client = create(:incomplete_client, trainer: trainer, email: "mine@example.com")

    expect(call(client, email: "taken@example.com").errors).to include(email: [ :taken ])
    expect(call(client, name: "", email: "").errors).to include(name: [ :blank ])
    expect(call(client, email: "bad").errors).to include(email: [ :invalid ])
    expect(client.reload.email).to eq("mine@example.com")
  end

  it "changes the login email of a completed client and keeps the password (SPEC 2.4)" do
    client = create(:completed_client, trainer: trainer, email: "old@example.com")
    digest = client.encrypted_password

    expect(call(client, email: "new@example.com")).to be_success

    client.reload
    expect(client.encrypted_password).to eq(digest)
    expect(User.find_for_authentication(email: "new@example.com")).to eq(client)
    expect(User.find_for_authentication(email: "old@example.com")).to be_nil
    expect(client.valid_password?("Heslo-12345678")).to be(true)
  end

  it "keeps the completed account, history and trainer" do
    client = create(:completed_client, trainer: trainer)
    booking = create(:booking, trainer: trainer, client: client)

    call(client, email: "other@example.com")

    expect(client.reload).to have_attributes(trainer_id: trainer.id)
    expect(client.invitation_accepted_at).to be_present
    expect(booking.reload.client_id).to eq(client.id)
  end

  it "clears an unused password reset token when the email changes (5.4)" do
    client = create(:completed_client, trainer: trainer)
    client.send_reset_password_instructions
    expect(client.reload.reset_password_token).to be_present

    call(client, email: "other@example.com")

    expect(client.reload.reset_password_token).to be_nil
  end

  it "invalidates the invitation of an incomplete client when the email changes (SPEC 2.4)" do
    client = create(:incomplete_client, trainer: trainer)
    token = invite_and_get_token(client)

    call(client, email: "other@example.com")

    client.reload
    expect(client).to have_attributes(invitation_token: nil, invitation_created_at: nil, invitation_sent_at: nil)
    expect(client.invitation_state).to eq(:not_sent)
    expect(Invitations::Accept.find_client(token)).to be_nil
    expect(Invitations::Send.call(actor: trainer, client: client)).to be_success
  end

  it "keeps a valid invitation when only the name changes" do
    client = create(:incomplete_client, trainer: trainer)
    invite_and_get_token(client)

    call(client, name: "Iné Meno")

    expect(client.reload.invitation_state).to eq(:valid)
  end

  it "keeps a valid invitation when the email changes only by case or whitespace" do
    client = create(:incomplete_client, trainer: trainer, email: "eva@example.com")
    token = invite_and_get_token(client)

    expect(call(client, email: "EVA@example.com")).to be_success
    expect(call(client, email: " eva@example.com ")).to be_success

    expect(client.reload.invitation_state).to eq(:valid)
    expect(Invitations::Accept.find_client(token)).to eq(client)
  end

  it "keeps the submitted values when a concurrent duplicate email hits the unique index" do
    client = create(:incomplete_client, trainer: trainer, email: "mine@example.com")
    allow_any_instance_of(User).to receive(:save).and_raise(ActiveRecord::RecordNotUnique)

    result = call(client, name: "Nové Meno", email: "new@example.com")

    expect(result).not_to be_success
    expect(result.errors).to include(email: [ :taken ])
    expect(result.record).to have_attributes(name: "Nové Meno", email: "new@example.com")
  end

  it "does not touch another trainer's client" do
    foreign = create(:incomplete_client)

    expect { call(foreign, name: "X") }.to raise_error(ActiveRecord::RecordNotFound)
    expect(foreign.reload.name).not_to eq("X")
  end
end
