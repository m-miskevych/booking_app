# Demo data for local use (DESIGN.md 3.3). Development only, idempotent, sends no email.
namespace :demo do
  desc "Create demo trainer, clients, availability and bookings (development only)"
  task seed: :environment do
    abort "demo:seed works in development only." unless Rails.env.development?

    DemoSeed.call
  end
end

module DemoSeed
  PASSWORD = "Heslo-Demo-2026".freeze
  TRAINER_EMAIL = "trener@example.com".freeze

  module_function

  def call
    ActiveRecord::Base.transaction do
      trainer = find_or_create_user(name: "Demo Tréner", email: TRAINER_EMAIL, role: "trainer", password: PASSWORD)
      ana, boris, cyril = [
        [ "Anna Nováková", "anna@example.com" ],
        [ "Boris Horváth", "boris@example.com" ],
        [ "Cyril Kováč", "cyril@example.com" ]
      ].map { |name, email| completed_client(trainer, name, email) }
      find_or_create_user(name: "Dana Nedokončená", email: "dana@example.com", role: "client", trainer: trainer)
      find_or_create_user(name: "Emil Neaktívny", email: "emil@example.com", role: "client", trainer: trainer,
        password: PASSWORD, active: false, invitation_accepted_at: Time.current)

      create_availability(trainer)
      create_bookings(trainer, ana, boris, cyril)
    end
    puts "Demo data ready. Trainer: #{TRAINER_EMAIL}, password: #{PASSWORD}"
  end

  def completed_client(trainer, name, email)
    find_or_create_user(name: name, email: email, role: "client", trainer: trainer,
      password: PASSWORD, invitation_accepted_at: Time.current)
  end

  def find_or_create_user(email:, **attributes)
    User.find_by(email: email) || User.create!(email: email, **attributes)
  end

  # Availability 08:00-16:00 (Europe/Bratislava) for the next 7 days.
  # Re-runs keep existing data: nothing is added if the trainer already has any.
  def create_availability(trainer)
    return if trainer.availability_ranges.exists?

    (1..7).each do |offset|
      date = Time.zone.today + offset
      AvailabilityRange.find_or_create_by!(
        trainer: trainer, starts_at: local(date, 8), ends_at: local(date, 16)
      )
    end
  end

  def create_bookings(trainer, ana, boris, cyril)
    return if Booking.exists?(trainer: trainer)

    today = Time.zone.today
    confirmed(trainer, ana, local(today + 2, 10), created_by: ana)
    confirmed(trainer, boris, local(today + 3, 11), created_by: trainer)
    confirmed(trainer, cyril, local(today - 2, 10), created_by: trainer)
    cancelled(trainer, ana, local(today + 4, 10), by: trainer, late: false)
    # Late cancellation (7.4): the client cancelled 3 hours before a training that is now in the past.
    late_start = local(today - 1, 14)
    cancelled(trainer, boris, late_start, by: boris, late: true, cancelled_at: late_start - 3.hours)
  end

  def confirmed(trainer, client, starts_at, created_by:)
    Booking.find_or_create_by!(trainer: trainer, client: client, starts_at: starts_at) do |booking|
      booking.created_by = created_by
    end
  end

  def cancelled(trainer, client, starts_at, by:, late:, cancelled_at: Time.current)
    Booking.find_or_create_by!(trainer: trainer, client: client, starts_at: starts_at) do |booking|
      booking.created_by = client
      booking.status = "cancelled"
      booking.cancelled_at = cancelled_at
      booking.cancelled_by = by
      booking.late_cancellation = late
    end
  end

  def local(date, hour)
    Time.zone.local(date.year, date.month, date.day, hour, 0)
  end
end
