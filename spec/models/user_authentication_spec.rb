require "rails_helper"

RSpec.describe User, "authentication" do
  describe "Devise configuration (DESIGN.md 5.1)" do
    it "uses exactly the planned modules" do
      expect(described_class.devise_modules).to match_array(%i[database_authenticatable recoverable validatable invitable])
    end

    it "uses the planned settings" do
      expect(Devise.paranoid).to be(true)
      expect(Devise.reset_password_within).to eq(15.minutes)
      expect(Devise.sign_in_after_reset_password).to be(false)
      expect(Devise.invite_for).to eq(3.days)
      expect(Devise.password_length).to eq(1..128)
      expect(Devise.case_insensitive_keys).to eq([ :email ])
      expect(Devise.strip_whitespace_keys).to eq([ :email ])
      expect(Devise.send_password_change_notification).to be(false)
    end
  end

  describe "#active_for_authentication? and #inactive_message" do
    it "allows trainers and active, completed clients" do
      expect(build(:trainer)).to be_active_for_authentication
      expect(build(:completed_client)).to be_active_for_authentication
    end

    it "rejects a deactivated client with the deactivation message" do
      client = build(:deactivated_client)

      expect(client).not_to be_active_for_authentication
      expect(client.inactive_message).to eq(:deactivated)
    end

    it "rejects an incomplete client with a message translated like invalid credentials" do
      client = build(:client_with_valid_invitation)

      expect(client).not_to be_active_for_authentication
      expect(client.inactive_message).to eq(:not_completed)
      expect(I18n.t("devise.failure.not_completed")).to eq(I18n.t("devise.failure.invalid"))
    end
  end

  describe "#send_reset_password_instructions" do
    before { ActionMailer::Base.deliveries.clear }

    it "sends for trainers and completed clients, also deactivated ones" do
      [ create(:trainer), create(:completed_client), create(:deactivated_client) ].each(&:send_reset_password_instructions)

      expect(ActionMailer::Base.deliveries.size).to eq(3)
    end

    it "does nothing for incomplete clients and creates no token" do
      client = create(:client_with_valid_invitation)

      expect(client.send_reset_password_instructions).to be_nil
      expect(ActionMailer::Base.deliveries).to be_empty
      expect(client.reload.reset_password_token).to be_nil
    end
  end

  describe "#reset_password_period_valid?" do
    it "is valid until 15 minutes after sending and invalid from the 15th minute on" do
      user = build(:trainer)
      travel_to(Time.zone.local(2026, 12, 28, 10, 0, 0))
      user.reset_password_sent_at = Time.current

      expect(user.reset_password_period_valid?).to be(true)
      travel_to(Time.zone.local(2026, 12, 28, 10, 14, 59))
      expect(user.reset_password_period_valid?).to be(true)
      travel_to(Time.zone.local(2026, 12, 28, 10, 15, 0))
      expect(user.reset_password_period_valid?).to be(false)
    end

    it "is invalid without a sending time" do
      expect(build(:trainer).reset_password_period_valid?).to be(false)
    end
  end

  describe "stored tokens" do
    it "stores the reset token as a digest, never the raw token" do
      user = create(:trainer)
      raw = user.send_reset_password_instructions

      expect(raw).to be_present
      expect(user.reload.reset_password_token).not_to eq(raw)
      expect(described_class.with_reset_password_token(raw)).to eq(user)
    end
  end
end
