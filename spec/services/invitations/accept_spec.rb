require "rails_helper"

RSpec.describe Invitations::Accept do
  let(:trainer) { create(:trainer) }
  let(:client) { create(:incomplete_client, trainer: trainer, name: "Eva Nováková", email: "eva@example.com") }
  let(:password) { "Silne-heslo-2026" }

  def accept(token, pw = password, confirmation = pw)
    described_class.call(token: token, password: pw, password_confirmation: confirmation)
  end

  it "completes the same record, links it to the inviting trainer and consumes the token (SPEC 7.1)" do
    token = invite_and_get_token(client)

    expect { @result = accept(token) }.not_to change(User, :count)

    expect(@result).to be_success
    client.reload
    expect(client).to be_completed
    expect(client).to be_can_log_in
    expect(client).to have_attributes(trainer_id: trainer.id, invitation_token: nil, name: "Eva Nováková", email: "eva@example.com")
    expect(client.valid_password?(password)).to be(true)
    expect(client.invitation_state).to eq(:accepted)
  end

  it "is single use" do
    token = invite_and_get_token(client)
    accept(token)

    result = accept(token, "Ine-heslo-2027!")

    expect(result).to be_invalid
    expect(result.errors).to eq(base: [ :invitation_invalid ])
    expect(client.reload.valid_password?(password)).to be(true)
  end

  it "rejects an unknown, blank or tampered token" do
    token = invite_and_get_token(client)

    [ "nonsense", "", nil, "#{token}x" ].each do |bad|
      expect(accept(bad).errors).to eq(base: [ :invitation_invalid ])
    end
    expect(client.reload).not_to be_completed
  end

  it "accepts until 3 days after sending and rejects from then on (SPEC 2.2)" do
    token = nil
    freeze_time do
      token = invite_and_get_token(client)
      travel 3.days - 1.second
      expect(Invitations::Accept.find_client(token).invitation_state).to eq(:valid)
      travel 1.second
      expect(accept(token).errors).to eq(base: [ :invitation_invalid ])
    end
    expect(client.reload).not_to be_completed
  end

  it "accepts at 3 days minus one second" do
    token = nil
    freeze_time do
      token = invite_and_get_token(client)
      travel 3.days - 1.second
      expect(accept(token)).to be_success
    end
  end

  it "rejects a deactivated client and consumes nothing" do
    token = invite_and_get_token(client)
    client.update!(active: false)

    result = accept(token)

    expect(result.errors).to eq(base: [ :client_inactive ])
    expect(client.reload).not_to be_completed
    expect(client.invitation_token).to be_present
  end

  it "keeps the token valid after a weak password and reports every unmet rule (SPEC 17.1)" do
    token = invite_and_get_token(client)

    result = accept(token, "abc")

    expect(result).to be_invalid
    expect(result.errors[:password]).to contain_exactly(:too_short, :missing_uppercase, :missing_digit, :missing_special)
    expect(client.reload).not_to be_completed
    expect(client.invitation_token).to be_present
    expect(accept(token)).to be_success
  end

  it "applies the password length boundaries (SPEC 17.1)" do
    token = invite_and_get_token(client)

    expect(accept(token, "Abcdefgh1!x").errors[:password]).to eq([ :too_short ])
    expect(accept(token, "A1!#{'a' * 126}").errors[:password]).to eq([ :too_long ])
    expect(accept(token, "A1!#{'a' * 125}")).to be_success
  end

  it "accepts exactly 12 characters" do
    token = invite_and_get_token(client)

    expect(accept(token, "Abcdefgh1!xy")).to be_success
  end

  it "rejects each missing character class" do
    token = invite_and_get_token(client)

    expect(accept(token, "abcdefgh1!xy").errors[:password]).to eq([ :missing_uppercase ])
    expect(accept(token, "Abcdefghi!xy").errors[:password]).to eq([ :missing_digit ])
    expect(accept(token, "Abcdefgh1xyz").errors[:password]).to eq([ :missing_special ])
  end

  it "rejects a mismatching confirmation and a missing confirmation" do
    token = invite_and_get_token(client)

    expect(accept(token, password, "Jine-heslo-2026").errors).to have_key(:password_confirmation)
    expect(accept(token, password, nil).errors).to have_key(:password_confirmation)
    expect(client.reload).not_to be_completed
  end

  it "does not let a password recovery complete the invitation (5.4)" do
    invite_and_get_token(client)
    ActionMailer::Base.deliveries.clear

    client.send_reset_password_instructions

    expect(ActionMailer::Base.deliveries).to be_empty
    expect(client.reload).not_to be_completed
  end
end
