module BookingsHelper
  # Slovak messages of one field (or :base) from a service result's error keys.
  def booking_messages(errors, field)
    Array(errors && errors[field]).map { |key| t("errors.bookings.#{key}") }
  end

  def booking_status_label(booking) = t("bookings.status.#{booking.status}")

  def booking_summary_line(booking)
    "#{l(booking.starts_at, format: :date_only)}, #{calendar_time_range(booking.starts_at, booking.ends_at)}"
  end

  # Local end time ("HH:MM") of a session starting at the given "HH:MM"; blank for anything else.
  def session_end_for(start_time)
    return "" unless AvailabilityHelper::HALF_HOUR_TIMES.include?(start_time)

    hour, minute = start_time.split(":").map(&:to_i)
    total = (hour * 60) + minute + 60
    format("%<h>02d:%<m>02d", h: (total / 60) % 24, m: total % 60)
  end
end
