module AvailabilityHelper
  HALF_HOUR_TIMES = (0..47).map { |slot| format("%<h>02d:%<m>02d", h: slot / 2, m: (slot % 2) * 30) }.freeze

  def half_hour_options = HALF_HOUR_TIMES

  # Slovak messages of one field (or :base) from a service result's error keys.
  def availability_messages(errors, field)
    Array(errors && errors[field]).map { |key| t("errors.availability.#{key}") }
  end

  def local_time_value(instant) = l(instant, format: :time_only)
end
