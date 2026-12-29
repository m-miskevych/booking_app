module CalendarHelper
  # Hours shown by default on the trainer calendar axis (DESIGN.md 6.5, 7.8).
  CALENDAR_DEFAULT_HOURS = (6...22)
  CALENDAR_HOUR_HEIGHT_REM = 3

  # Hour axis for the displayed days: 6:00–22:00, widened to whole hours so that every
  # availability range and booking touching one of the days is fully visible. All days
  # of a week share one axis (DESIGN.md 7.8).
  def calendar_hours(days, entries)
    first = CALENDAR_DEFAULT_HOURS.begin
    last = CALENDAR_DEFAULT_HOURS.end
    days.each do |date|
      entries.each do |entry|
        span = calendar_day_minutes(entry.starts_at, entry.ends_at, date)
        next unless span

        first = [ first, span.first / 60 ].min
        last = [ last, (span.last + 59) / 60 ].max
      end
    end
    (first...last)
  end

  # Position of the part of [starts_at, ends_at) that lies on `date`, as percentages of
  # the hour axis `hours` by local wall-clock time; nil when it does not touch the date.
  # A session crossing midnight is drawn on both days (DESIGN.md 7.8).
  def calendar_segment(starts_at, ends_at, date, hours)
    span = calendar_day_minutes(starts_at, ends_at, date)
    return nil unless span

    total = hours.size * 60.0
    top = span.first - (hours.begin * 60)
    { top: (top * 100 / total).round(3), height: ((span.last - span.first) * 100 / total).round(3) }
  end

  def calendar_segment_style(segment)
    "top: #{segment[:top]}%; height: #{segment[:height]}%;"
  end

  # Vertical position of the hour mark `hour` on the axis `hours`, in percent.
  def calendar_hour_top(hour, hours)
    ((hour - hours.begin) * 100.0 / hours.size).round(3)
  end

  def calendar_column_style(hours)
    "height: #{hours.size * CALENDAR_HOUR_HEIGHT_REM}rem;"
  end

  def calendar_time_range(starts_at, ends_at)
    "#{l(starts_at, format: :time_only)}–#{l(ends_at, format: :time_only)}"
  end

  def calendar_link_params(date:, view:)
    { date: date.iso8601, view: view }
  end

  private

  # Local wall-clock minutes [from, to] of the part of [starts_at, ends_at) on `date`
  # (0..1440); nil when it does not touch the date.
  def calendar_day_minutes(starts_at, ends_at, date)
    day_start, day_end = TimeInput.day_bounds(date)
    return nil unless starts_at < day_end && ends_at > day_start

    from = starts_at <= day_start ? 0 : minutes_of_day(starts_at)
    to = ends_at >= day_end ? 1440 : minutes_of_day(ends_at)
    [ from, to ]
  end

  def minutes_of_day(instant)
    local = instant.in_time_zone(TimeInput.zone)
    (local.hour * 60) + local.min
  end
end
