# Outcome of a service call (DESIGN.md 6.4). Controllers map it to a response.
class Result
  STATUSES = %i[success invalid conflict blocked confirmation_required].freeze

  attr_reader :status, :record, :errors, :affected_bookings, :warning

  def initialize(status, record: nil, errors: {}, affected_bookings: [], warning: nil)
    raise ArgumentError, "unknown status #{status.inspect}" unless STATUSES.include?(status)

    @status = status
    @record = record
    @errors = errors
    @affected_bookings = affected_bookings
    @warning = warning
  end

  def self.success(record = nil) = new(:success, record: record)

  def self.invalid(record = nil, errors: {}) = new(:invalid, record: record, errors: errors)

  def self.blocked(record = nil, affected_bookings: [], errors: {})
    new(:blocked, record: record, affected_bookings: affected_bookings, errors: errors)
  end

  def self.conflict(record = nil, errors: {}) = new(:conflict, record: record, errors: errors)

  # The action needs an acknowledgement first; nothing has been changed.
  def self.confirmation_required(record = nil, warning: :late_cancellation)
    new(:confirmation_required, record: record, warning: warning)
  end

  # Error keys of a record by attribute, for example { email: [:taken] }.
  def self.errors_of(record)
    record.errors.group_by_attribute.transform_values { |errors| errors.map(&:type) }
  end

  STATUSES.each do |name|
    define_method(:"#{name}?") { status == name }
  end

  def error?(key, attribute = :base)
    Array(errors[attribute]).include?(key)
  end
end
