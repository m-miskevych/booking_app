require "net/smtp"

# One model for both roles (DESIGN.md §4.2). Client and invitation states are
# derived from timestamps, never stored (§4.6, D10).
class User < ApplicationRecord
  ROLES = %w[trainer client].freeze
  INVITATION_VALIDITY = 3.days
  EMAIL_DELIVERY_ERRORS = [
    Net::SMTPError, IOError, SystemCallError, Timeout::Error, SocketError,
    OpenSSL::SSL::SSLError
  ].freeze

  devise :database_authenticatable, :recoverable, :validatable, :invitable

  belongs_to :trainer, class_name: "User", optional: true, inverse_of: :clients
  has_many :clients, class_name: "User", foreign_key: :trainer_id, inverse_of: :trainer
  has_many :availability_ranges, foreign_key: :trainer_id, inverse_of: :trainer
  has_many :trainer_bookings, class_name: "Booking", foreign_key: :trainer_id, inverse_of: :trainer
  has_many :client_bookings, class_name: "Booking", foreign_key: :client_id, inverse_of: :client

  # Clients that can be booked: active and completed (DESIGN.md 4.6).
  scope :bookable, -> { where(role: "client", active: true).where.not(invitation_accepted_at: nil) }

  before_validation :strip_name

  validates :name, presence: true
  validates :role, inclusion: { in: ROLES }
  validate :trainer_link_matches_role
  validates :password, password_strength: true, allow_blank: true

  def trainer? = role == "trainer"
  def client? = role == "client"

  # Account completed: trainers always, clients once the invitation is accepted.
  def completed?
    trainer? || invitation_accepted_at.present?
  end

  def can_log_in?
    trainer? || (client? && active? && completed?)
  end

  def can_be_booked?
    client? && active? && completed?
  end

  # First match wins: :accepted, :not_sent, :valid, :expired.
  def invitation_state(now = Time.current)
    return :accepted if invitation_accepted_at.present?
    return :not_sent if invitation_token.nil? || invitation_sent_at.nil?

    invitation_expires_at > now ? :valid : :expired
  end

  def invitation_expires_at
    invitation_sent_at && invitation_sent_at + INVITATION_VALIDITY
  end

  def invitation_acceptable?(now = Time.current)
    client? && active? && invitation_state(now) == :valid
  end

  # A client without a completed account has no password, except while
  # accepting an invitation. Trainers fall through to Devise (new ones need a
  # password; saved ones need not retype it).
  def password_required?
    return true if accepting_invitation?
    return false if client? && invitation_accepted_at.nil?

    super
  end

  # Devise checks this on every request, so a client deactivated while logged in
  # loses access on the next request (DESIGN.md 5.1, R7).
  def active_for_authentication?
    super && can_log_in?
  end

  def inactive_message
    if client? && !active?
      :deactivated
    elsif client? && !completed?
      :not_completed
    else
      super
    end
  end

  # Recovery must never complete an invitation: incomplete clients get no email
  # (DESIGN.md 5.4). A delivery failure is logged without the token and does not
  # change the generic response (7.10).
  def send_reset_password_instructions
    return unless completed?

    super
  rescue *EMAIL_DELIVERY_ERRORS => e
    Rails.logger.error("Password reset email could not be sent (#{e.class})")
    nil
  end

  # The link is valid for 15 minutes and invalid from the 15th minute on
  # (SPEC 19.2); Devise's own check would still accept exactly 15 minutes.
  def reset_password_period_valid?
    reset_password_sent_at.present? &&
      reset_password_sent_at + self.class.reset_password_within > Time.current
  end

  private

  def strip_name
    self.name = name.strip if name.respond_to?(:strip)
  end

  def trainer_link_matches_role
    if client?
      if trainer.nil?
        errors.add(:trainer, :blank)
      elsif !trainer.trainer?
        errors.add(:trainer, :invalid)
      end
    elsif trainer? && trainer.present?
      errors.add(:trainer, :present)
    end
  end
end
