module CalendarHelper
  # Position of the part of [starts_at, ends_at) that lies on `date`, as percentages of
  # the 24-hour column by local wall-clock time; nil when it does not touch the date.
  # A session crossing midnight is drawn on both days (DESIGN.md 7.8).
  def calendar_segment(starts_at, ends_at, date)
    day_start, day_end = TimeInput.day_bounds(date)
    return nil unless starts_at < day_end && ends_at > day_start

    top = starts_at <= day_start ? 0 : minutes_of_day(starts_at)
    bottom = ends_at >= day_end ? 1440 : minutes_of_day(ends_at)
    { top: (top / 14.4).round(3), height: ((bottom - top) / 14.4).round(3) }
  end

  def calendar_segment_style(segment)
    "top: #{segment[:top]}%; height: #{segment[:height]}%;"
  end

  def calendar_time_range(starts_at, ends_at)
    "#{l(starts_at, format: :time_only)}–#{l(ends_at, format: :time_only)}"
  end

  def calendar_link_params(date:, view:)
    { date: date.iso8601, view: view }
  end

  private

  def minutes_of_day(instant)
    local = instant.in_time_zone(TimeInput.zone)
    (local.hour * 60) + local.min
  end
end
