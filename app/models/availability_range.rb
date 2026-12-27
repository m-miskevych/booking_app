# A time range in which a trainer can be booked (DESIGN.md §4.3). Overlap is
# enforced by the database; the one-local-date rule belongs to §7.5.
class AvailabilityRange < ApplicationRecord
  belongs_to :trainer, class_name: "User", inverse_of: :availability_ranges

  validates :starts_at, :ends_at, presence: true
  validate :ends_after_start
  validate :trainer_is_trainer

  private

  def ends_after_start
    return if starts_at.blank? || ends_at.blank?

    errors.add(:ends_at, :must_be_after_start) unless ends_at > starts_at
  end

  def trainer_is_trainer
    errors.add(:trainer, :invalid) if trainer && !trainer.trainer?
  end
end
