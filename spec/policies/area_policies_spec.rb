require "rails_helper"

RSpec.describe "Role area policies" do
  let(:trainer) { build_stubbed(:trainer) }
  let(:client) { build_stubbed(:completed_client) }
  let(:deactivated) { build_stubbed(:deactivated_client) }
  let(:incomplete) { build_stubbed(:incomplete_client) }

  describe TrainerAreaPolicy do
    it "allows only trainers" do
      expect(described_class.new(trainer, :trainer_area).access?).to be(true)
      expect(described_class.new(client, :trainer_area).access?).to be(false)
      expect(described_class.new(nil, :trainer_area).access?).to be(false)
    end
  end

  describe ClientAreaPolicy do
    it "allows only clients who may log in" do
      expect(described_class.new(client, :client_area).access?).to be(true)
      expect(described_class.new(trainer, :client_area).access?).to be(false)
      expect(described_class.new(deactivated, :client_area).access?).to be(false)
      expect(described_class.new(incomplete, :client_area).access?).to be(false)
      expect(described_class.new(nil, :client_area).access?).to be(false)
    end
  end

  describe ApplicationPolicy do
    it "denies everything by default" do
      policy = described_class.new(trainer, :anything)

      expect([ policy.index?, policy.show?, policy.create?, policy.new?, policy.update?, policy.edit?, policy.destroy? ]).to all(be(false))
    end
  end
end
