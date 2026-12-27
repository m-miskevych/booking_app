require "rails_helper"

RSpec.describe Clients::Create do
  let!(:trainer) { create(:trainer) }

  def call(**overrides)
    described_class.call(actor: trainer, name: "Eva Nováková", email: "eva@example.com", **overrides)
  end

  it "creates an active client of the trainer without a password and without an invitation (SPEC 2.1)" do
    ActionMailer::Base.deliveries.clear

    result = nil
    expect { result = call }.to change(User, :count).by(1)

    client = result.record
    expect(result).to be_success
    expect(client).to have_attributes(role: "client", trainer_id: trainer.id, active: true, email: "eva@example.com",
      encrypted_password: "", invitation_token: nil, invitation_sent_at: nil)
    expect(client.invitation_state).to eq(:not_sent)
    expect(ActionMailer::Base.deliveries).to be_empty
  end

  it "normalizes name and email" do
    client = call(name: "  Eva  ", email: "  EVA@Example.COM ").record

    expect(client).to have_attributes(name: "Eva", email: "eva@example.com")
  end

  it "rejects missing fields and an invalid email without creating a record" do
    result = nil
    expect { result = call(name: "", email: "") }.not_to change(User, :count)
    expect(result).to be_invalid
    expect(result.errors).to include(name: [ :blank ], email: include(:blank))

    expect { result = call(email: "not-an-email") }.not_to change(User, :count)
    expect(result.errors).to include(email: [ :invalid ])
  end

  it "rejects an email used by any user, also in another case (SPEC 2.1)" do
    create(:trainer, email: "eva@example.com")
    other = create(:incomplete_client, email: "jan@example.com")

    expect { call }.not_to change(User, :count)
    expect(call.errors).to include(email: [ :taken ])
    expect(call(email: "JAN@example.com").errors).to include(email: [ :taken ])
    expect(other.reload.trainer_id).not_to eq(trainer.id)
  end

  it "ignores nothing it was not given: the trainer is always the actor" do
    other_trainer = create(:trainer)

    expect(call.record.trainer_id).to eq(trainer.id)
    expect(other_trainer.clients).to be_empty
  end

  it "refuses a client actor" do
    client = create(:completed_client)

    expect { described_class.call(actor: client, name: "A", email: "a@example.com") }.to raise_error(ArgumentError)
  end
end
