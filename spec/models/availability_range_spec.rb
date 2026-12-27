require "rails_helper"

RSpec.describe AvailabilityRange do
  let!(:trainer) { create(:trainer) }

  def range(trainer, from, to)
    build(:availability_range, trainer: trainer, starts_at: Time.utc(2030, 1, 7, *from), ends_at: Time.utc(2030, 1, 7, *to))
  end

  it "has a valid factory" do
    expect(build(:availability_range)).to be_valid
  end

  it "requires the end to be after the start in the model and the database" do
    expect(range(trainer, [ 10 ], [ 10 ])).not_to be_valid
    expect(range(trainer, [ 10 ], [ 9 ])).not_to be_valid
    violate_constraint("availability_ranges_ends_after_starts") { range(trainer, [ 10 ], [ 10 ]).save!(validate: false) }
  end

  it "requires a trainer role" do
    expect(build(:availability_range, trainer: create(:completed_client))).not_to be_valid
  end

  it "stores timestamps in UTC" do
    saved = create(:availability_range, trainer: trainer, starts_at: Time.zone.local(2030, 1, 7, 9, 0), ends_at: Time.zone.local(2030, 1, 7, 10, 0))
    expect(saved.reload.starts_at.utc).to eq(Time.utc(2030, 1, 7, 8, 0))
    expect(described_class.connection.select_value("SELECT starts_at FROM availability_ranges WHERE id = #{saved.id}"))
      .to eq(Time.utc(2030, 1, 7, 8, 0))
  end

  describe "overlap protection" do
    before { range(trainer, [ 8 ], [ 12 ]).save! }

    it "rejects a partially overlapping, contained, and containing range" do
      violate_constraint("availability_ranges_no_overlap") { range(trainer, [ 11 ], [ 13 ]).save!(validate: false) }
      violate_constraint("availability_ranges_no_overlap") { range(trainer, [ 9 ], [ 10 ]).save!(validate: false) }
      violate_constraint("availability_ranges_no_overlap") { range(trainer, [ 7 ], [ 13 ]).save!(validate: false) }
    end

    it "rejects an identical range" do
      violate_constraint("availability_ranges_no_overlap") { range(trainer, [ 8 ], [ 12 ]).save!(validate: false) }
    end

    it "allows adjacent ranges" do
      expect { range(trainer, [ 12 ], [ 13 ]).save! }.not_to raise_error
      expect { range(trainer, [ 7 ], [ 8 ]).save! }.not_to raise_error
    end

    it "allows the same time for another trainer" do
      expect { range(create(:trainer), [ 8 ], [ 12 ]).save! }.not_to raise_error
    end
  end

  it "restricts deleting a trainer who has ranges" do
    range = create(:availability_range)
    reject_with(ActiveRecord::StatementInvalid, /RestrictViolation/) { range.trainer.delete }
  end
end
