require "rails_helper"

RSpec.describe AvailabilityRangePolicy do
  let(:trainer) { create(:trainer) }
  let(:other_trainer) { create(:trainer) }
  let(:client) { create(:completed_client, trainer: trainer) }
  let!(:own) { create(:availability_range, trainer: trainer) }
  let!(:foreign) { create(:availability_range, trainer: other_trainer) }

  it "scopes a trainer to own ranges and gives clients and visitors nothing" do
    expect(described_class::Scope.new(trainer, AvailabilityRange).resolve).to contain_exactly(own)
    expect(described_class::Scope.new(client, AvailabilityRange).resolve).to be_empty
    expect(described_class::Scope.new(nil, AvailabilityRange).resolve).to be_empty
  end

  it "lets a trainer create, update and remove own ranges only" do
    %i[update? destroy?].each do |action|
      expect(described_class.new(trainer, own).public_send(action)).to be(true)
      expect(described_class.new(trainer, foreign).public_send(action)).to be(false)
      expect(described_class.new(client, own).public_send(action)).to be(false)
      expect(described_class.new(nil, own).public_send(action)).to be(false)
    end
    expect(described_class.new(trainer, AvailabilityRange).create?).to be(true)
    expect(described_class.new(client, AvailabilityRange).create?).to be(false)
  end
end
