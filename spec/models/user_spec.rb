require "rails_helper"

RSpec.describe User do
  def raw_insert(attrs)
    now = Time.current
    described_class.insert_all!([ { name: "N", email: "raw#{SecureRandom.hex(3)}@example.com", role: "trainer",
                                    created_at: now, updated_at: now }.merge(attrs) ])
  end

  describe "normalization" do
    it "strips and downcases the email and strips the name" do
      user = create(:trainer, email: "  Anna@Example.COM ", name: "  Anna  ")
      expect(user.reload.email).to eq("anna@example.com")
      expect(user.name).to eq("Anna")
    end

    it "keeps absent tokens as NULL" do
      user = create(:trainer)
      expect(user.reload.reset_password_token).to be_nil
      expect(user.invitation_token).to be_nil
    end
  end

  describe "validations" do
    it "requires name and a valid role" do
      expect(build(:trainer, name: "  ")).not_to be_valid
      expect(build(:trainer, role: "admin")).not_to be_valid
    end

    it "requires a trainer for a client and none for a trainer" do
      expect(build(:incomplete_client, trainer: nil)).not_to be_valid
      expect(build(:incomplete_client, trainer: create(:completed_client))).not_to be_valid
      expect(build(:trainer, trainer: create(:trainer))).not_to be_valid
    end

    it "enforces the password rules on a trainer" do
      user = build(:trainer, password: "weakpass")
      expect(user).not_to be_valid
      expect(user.errors.details[:password].pluck(:error))
        .to contain_exactly(:too_short, :missing_uppercase, :missing_digit, :missing_special)
    end

    it "has a Slovak message for every password rule" do
      user = build(:trainer, password: "abc")
      user.valid?
      expect(user.errors[:password]).to contain_exactly(
        "Heslo musí mať aspoň 12 znakov.",
        "Heslo musí obsahovať aspoň jedno veľké písmeno.",
        "Heslo musí obsahovať aspoň jednu číslicu.",
        "Heslo musí obsahovať aspoň jeden špeciálny znak."
      )
      user.password = "Aa1!" + "x" * 125
      user.valid?
      expect(user.errors[:password]).to eq([ "Heslo môže mať najviac 128 znakov." ])
    end

    it "reports too_long only once" do
      user = build(:trainer, password: "Aa1!" + "x" * 125)
      user.valid?
      expect(user.errors.details[:password].pluck(:error)).to eq([ :too_long ])
    end

    it "requires a password for a trainer" do
      expect(build(:trainer, password: nil)).not_to be_valid
    end

    it "lets a saved trainer be updated without a password" do
      trainer = create(:trainer)
      expect(User.find(trainer.id).update(name: "T2")).to be(true)
    end

    it "does not require a password for an incomplete client" do
      expect(build(:incomplete_client)).to be_valid
    end

    it "requires a password when a client accepts the invitation" do
      client = create(:client_with_valid_invitation)
      client.instance_variable_set(:@accepting_invitation, true)
      expect(client.password_required?).to be(true)
    end

    it "requires a password for a completed client" do
      client = create(:completed_client)
      client.password = "weak"
      expect(client).not_to be_valid
    end
  end

  describe "associations" do
    it "links clients to their trainer" do
      client = create(:completed_client)
      expect(client.trainer.clients).to contain_exactly(client)
    end
  end

  describe "database constraints" do
    it "rejects an unknown role" do
      violate_constraint("users_role_check") { raw_insert(role: "admin") }
    end

    it "rejects a blank name" do
      violate_constraint("users_name_not_blank") { raw_insert(name: "  ") }
    end

    it "rejects a non-normalized or empty email" do
      violate_constraint("users_email_normalized") { raw_insert(email: "Upper@example.com") }
      violate_constraint("users_email_normalized") { raw_insert(email: " a@example.com") }
      violate_constraint("users_email_normalized") { raw_insert(email: "") }
    end

    it "keeps email unique globally, case-insensitively after normalization" do
      create(:trainer, email: "same@example.com")
      expect(build(:trainer, email: " SAME@example.com ")).not_to be_valid
      reject_with(ActiveRecord::RecordNotUnique, //) { raw_insert(email: "same@example.com") }
    end

    it "keeps email unique across trainers and clients of different trainers" do
      create(:incomplete_client, email: "c@example.com")
      expect(build(:trainer, email: "c@example.com")).not_to be_valid
      other = build(:incomplete_client, email: "c@example.com", trainer: create(:trainer))
      reject_with(ActiveRecord::RecordNotUnique, //) { other.save!(validate: false) }
    end

    it "requires a trainer exactly for clients" do
      trainer = create(:trainer)
      violate_constraint("users_role_trainer_consistency") { raw_insert(role: "trainer", trainer_id: trainer.id) }
      violate_constraint("users_role_trainer_consistency") { raw_insert(role: "client", trainer_id: nil) }
    end

    it "rejects a user that is their own trainer" do
      user = create(:trainer)
      violate_constraint("users_not_own_trainer") { user.update_columns(role: "client", trainer_id: user.id) }
    end

    it "rejects a trainer_id that references nothing" do
      reject_with(ActiveRecord::InvalidForeignKey, //) { raw_insert(role: "client", trainer_id: 0) }
    end

    it "restricts deleting a trainer who has clients" do
      client = create(:incomplete_client)
      reject_with(ActiveRecord::StatementInvalid, /RestrictViolation/) { client.trainer.delete }
    end

    it "keeps reset and invitation tokens unique when present, and allows many NULLs" do
      create(:trainer, reset_password_token: "abc", invitation_token: "inv")
      reject_with(ActiveRecord::RecordNotUnique, //) { create(:trainer, reset_password_token: "abc") }
      reject_with(ActiveRecord::RecordNotUnique, //) { create(:trainer, invitation_token: "inv") }
      expect { create_list(:trainer, 2) }.not_to raise_error
    end
  end

  describe "derived account states" do
    it "treats a trainer as completed and able to log in" do
      trainer = build(:trainer)
      expect(trainer.completed?).to be(true)
      expect(trainer.can_log_in?).to be(true)
      expect(trainer.can_be_booked?).to be(false)
    end

    it "treats an incomplete client as active, not completed, not bookable, unable to log in" do
      client = build(:incomplete_client)
      expect(client.active?).to be(true)
      expect(client.completed?).to be(false)
      expect(client.can_log_in?).to be(false)
      expect(client.can_be_booked?).to be(false)
    end

    it "lets a completed active client log in and be booked" do
      client = build(:completed_client)
      expect(client.completed?).to be(true)
      expect(client.can_log_in?).to be(true)
      expect(client.can_be_booked?).to be(true)
    end

    it "blocks a deactivated completed client" do
      client = build(:deactivated_client)
      expect(client.active?).to be(false)
      expect(client.can_log_in?).to be(false)
      expect(client.can_be_booked?).to be(false)
    end
  end

  describe "#invitation_state" do
    let(:now) { Time.utc(2030, 1, 10, 12, 0) }

    def client_sent_at(time, **attrs)
      build(:incomplete_client, invitation_token: "t", invitation_sent_at: time, invitation_created_at: time, **attrs)
    end

    it "is not_sent without a token or without a sent time" do
      expect(build(:incomplete_client).invitation_state(now)).to eq(:not_sent)
      expect(build(:incomplete_client, invitation_token: "t").invitation_state(now)).to eq(:not_sent)
      expect(build(:incomplete_client, invitation_sent_at: now).invitation_state(now)).to eq(:not_sent)
    end

    it "is valid until exactly sent_at + 3 days" do
      sent = now - 3.days + 1.second
      client = client_sent_at(sent)
      expect(client.invitation_state(now)).to eq(:valid)
      expect(client.invitation_expires_at).to eq(sent + 3.days)
      expect(client.invitation_acceptable?(now)).to be(true)
    end

    it "is expired at exactly sent_at + 3 days" do
      client = client_sent_at(now - 3.days)
      expect(client.invitation_state(now)).to eq(:expired)
      expect(client.invitation_acceptable?(now)).to be(false)
    end

    it "is accepted once accepted, even without a token" do
      client = build(:completed_client)
      expect(client.invitation_state(now)).to eq(:accepted)
      expect(client.invitation_acceptable?(now)).to be(false)
    end

    it "cannot be accepted by a deactivated client" do
      client = client_sent_at(now - 1.hour, active: false)
      expect(client.invitation_state(now)).to eq(:valid)
      expect(client.invitation_acceptable?(now)).to be(false)
    end

    it "is derived by the factories for valid and expired invitations" do
      expect(build(:client_with_valid_invitation).invitation_state).to eq(:valid)
      expect(build(:client_with_expired_invitation).invitation_state).to eq(:expired)
    end
  end
end
