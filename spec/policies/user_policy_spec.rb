require "rails_helper"

RSpec.describe UserPolicy do
  let(:trainer) { create(:trainer) }
  let(:other_trainer) { create(:trainer) }
  let!(:own) { create(:incomplete_client, trainer: trainer) }
  let!(:own_done) { create(:completed_client, trainer: trainer) }
  let!(:foreign) { create(:incomplete_client, trainer: other_trainer) }

  describe "scope" do
    it "gives a trainer only their own clients" do
      expect(described_class::Scope.new(trainer, User).resolve).to contain_exactly(own, own_done)
      expect(described_class::Scope.new(other_trainer, User).resolve).to contain_exactly(foreign)
    end

    it "gives a client only themselves and a visitor nothing" do
      expect(described_class::Scope.new(own_done, User).resolve).to contain_exactly(own_done)
      expect(described_class::Scope.new(nil, User).resolve).to be_empty
    end
  end

  describe "permissions" do
    %i[show? update? send_invitation? change_activation?].each do |action|
      it "allows #{action} for the own client only" do
        expect(described_class.new(trainer, own).public_send(action)).to be(true)
        expect(described_class.new(trainer, foreign).public_send(action)).to be(false)
        expect(described_class.new(own_done, own_done).public_send(action)).to be(false)
        expect(described_class.new(nil, own).public_send(action)).to be(false)
      end
    end

    it "does not use the inviter record for authorization" do
      own.update_columns(invited_by_type: "User", invited_by_id: other_trainer.id)

      expect(described_class.new(other_trainer, own.reload).show?).to be(false)
      expect(described_class.new(trainer, own).show?).to be(true)
    end

    it "lets only trainers list and create clients" do
      expect(described_class.new(trainer, User).index?).to be(true)
      expect(described_class.new(trainer, User).create?).to be(true)
      expect(described_class.new(own_done, User).index?).to be(false)
      expect(described_class.new(own_done, User).create?).to be(false)
    end

    it "never authorizes a trainer record as a client" do
      expect(described_class.new(trainer, other_trainer).show?).to be(false)
      expect(described_class.new(trainer, trainer).update?).to be(false)
    end
  end
end
