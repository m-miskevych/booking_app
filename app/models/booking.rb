# A 60-minute session (DESIGN.md §4.4). Only confirmed bookings block time.
class Booking < ApplicationRecord
  STATUSES = %w[confirmed cancelled].freeze
  DURATION = 60.minutes

  belongs_to :trainer, class_name: "User", inverse_of: :trainer_bookings
  belongs_to :client, class_name: "User", inverse_of: :client_bookings
  belongs_to :created_by, class_name: "User"
  belongs_to :cancelled_by, class_name: "User", optional: true

  scope :confirmed, -> { where(status: "confirmed") }
  scope :cancelled, -> { where(status: "cancelled") }
  # Overview tabs (DESIGN.md 7.6): a session in progress stays planned until it ends.
  scope :planned, ->(now = Time.current) { confirmed.where("ends_at > ?", now).order(:starts_at, :id) }
  scope :past, ->(now = Time.current) { confirmed.where("ends_at <= ?", now).order(starts_at: :desc, id: :desc) }

  # "Zrušené" lists (DESIGN.md 7.6): most recently cancelled first.
  scope :recently_cancelled, -> { cancelled.order(cancelled_at: :desc, id: :desc) }

  before_validation :set_ends_at

  validates :starts_at, :ends_at, presence: true
  validates :status, inclusion: { in: STATUSES }
  validate :participants_have_roles

  def confirmed? = status == "confirmed"
  def cancelled? = status == "cancelled"
  def cancelled_by_trainer? = cancelled? && cancelled_by_id == trainer_id

  private

  # The end is always computed, never taken from input (§5.5).
  def set_ends_at
    self.ends_at = starts_at + DURATION if starts_at.present?
  end

  def participants_have_roles
    errors.add(:trainer, :invalid) if trainer && !trainer.trainer?
    errors.add(:client, :invalid) if client && !client.client?
  end
end
