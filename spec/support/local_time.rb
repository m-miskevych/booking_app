# Local (Europe/Bratislava) instants for readable time-dependent specs.
module LocalTime
  def local(date, time) = TimeInput.parse(date: date, time: time)

  def range_for(trainer, date, from, to)
    create(:availability_range, trainer: trainer, starts_at: local(date, from), ends_at: local(date, to))
  end

  def booking_for(trainer, date, time, **attrs)
    create(:booking, trainer: trainer, starts_at: local(date, time), **attrs)
  end

  def spans(slots) = slots.map { |from, to| "#{from.in_time_zone.strftime('%H:%M')}-#{to.in_time_zone.strftime('%H:%M')}" }
end

RSpec.configure { |config| config.include LocalTime }
