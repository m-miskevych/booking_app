require "rails_helper"

# SPEC 6.1, 11.1, 14.1, 15.1, 15.2, 16.1, 18.1, 18.2 (cancellation), 20.1, 20.2, 4.2 and 10.2 (cancellation parts);
# DESIGN.md 5.5, 6.2, 6.4, 7.4, 7.6.
RSpec.describe "Cancellations", type: :request do
  let(:trainer) { create(:trainer) }
  let(:other_trainer) { create(:trainer) }
  let(:client) { create(:completed_client, trainer: trainer, name: "Anna Nováková") }
  let(:other_client) { create(:completed_client, trainer: trainer, name: "Boris Kováč") }
  let(:foreign_client) { create(:completed_client, trainer: other_trainer, name: "Cudzí Klient") }
  let(:date) { "2030-01-07" }
  let!(:booking) { booking_for(trainer, date, "10:00", client: client, created_by: trainer) }
  let(:back) { trainer_calendar_path(date: date, view: "day") }

  before { travel_to local("2030-01-01", "12:00") }

  describe "trainer cancels (SPEC 6.1)" do
    before { sign_in trainer }

    it "offers cancellation with a confirmation dialog and cancels with a flash and details of the cancelled booking" do
      get trainer_booking_path(booking, return_to: back)
      expect(response.body).to include("Zrušiť rezerváciu", "data-controller=\"confirm\"", "Naozaj chcete zrušiť túto rezerváciu?")
      expect(response.body).not_to include("late-warning")

      patch booking_cancellation_path(booking), params: { return_to: back }
      expect(response).to have_http_status(:see_other)
      expect(response).to redirect_to(trainer_booking_path(booking, return_to: back))
      follow_redirect!

      expect(response.body).to include("Rezervácia bola zrušená.", "Zrušená", "Zrušil", "tréner", %(href="#{CGI.escapeHTML(back)}"))
      expect(response.body).not_to include("Zrušiť rezerváciu", "Neskoré zrušenie")
      expect(booking.reload).to have_attributes(status: "cancelled", cancelled_by_id: trainer.id, late_cancellation: false)
    end

    it "removes the booking from the calendar, keeps it in the history and never marks it, even with 1 hour left" do
      travel_to local(date, "09:00")
      patch booking_cancellation_path(booking), params: { late_cancellation_acknowledged: "true" }

      expect(booking.reload).to have_attributes(status: "cancelled", late_cancellation: false)
      get trainer_calendar_path(date: date, view: "day")
      expect(response.body).not_to include("Anna Nováková")
      get trainer_cancellations_path
      expect(response.body).to include("Anna Nováková")
    end

    it "cancels a booking created by the client" do
      own = booking_for(trainer, date, "12:00", client: client, created_by: client)
      patch booking_cancellation_path(own)

      expect(own.reload).to have_attributes(status: "cancelled", cancelled_by_id: trainer.id)
    end

    it "rejects a repeated cancellation with 422 and leaves the first one" do
      patch booking_cancellation_path(booking)
      cancelled_at = booking.reload.cancelled_at
      travel_to local("2030-01-02", "12:00")
      patch booking_cancellation_path(booking)

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Rezervácia je už zrušená.")
      expect(booking.reload.cancelled_at).to eq(cancelled_at)
    end

    it "rejects a cancellation at the start time (SPEC 18.2), shows no cancel option and keeps the booking confirmed" do
      travel_to local(date, "10:00")
      get trainer_booking_path(booking)
      expect(response.body).not_to include("Zrušiť rezerváciu")

      patch booking_cancellation_path(booking)
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Rezerváciu už nemožno zrušiť, tréning sa už začal.")
      expect(response.body).not_to include("Začiatok tréningu musí byť v budúcnosti.")
      expect(booking.reload.status).to eq("confirmed")
    end

    it "answers 404 for a foreign booking and changes nothing (SPEC 16.1)" do
      foreign = create(:booking, trainer: other_trainer, client: foreign_client, starts_at: local(date, "10:00"))
      patch booking_cancellation_path(foreign)

      expect(response).to have_http_status(:not_found)
      expect(foreign.reload.status).to eq("confirmed")
    end
  end

  describe "client cancels (SPEC 11.1, 15.1)" do
    before { sign_in client }

    it "cancels without a warning when 12 hours remain, with no marker, and removes it from the confirmed overview" do
      get client_booking_path(booking, return_to: client_profile_path)
      expect(response.body).to include("Zrušiť rezerváciu")
      expect(response.body).not_to include("late-warning")

      patch booking_cancellation_path(booking), params: { return_to: client_profile_path }
      expect(response).to redirect_to(client_booking_path(booking, return_to: client_profile_path))
      follow_redirect!
      expect(response.body).to include("Rezervácia bola zrušená.", "Zrušená", "klient")
      expect(response.body).not_to include("Neskoré zrušenie")
      expect(booking.reload).to have_attributes(status: "cancelled", cancelled_by_id: client.id, late_cancellation: false)

      get client_profile_path
      expect(response.body).not_to include("7. 1. 2030")
    end

    it "shows the exact warning in the details below 12 hours and marks the cancellation after acknowledgement" do
      travel_to local(date, "10:00") - 12.hours + 1.second
      get client_booking_path(booking)
      expect(response.body).to include("Do začiatku tréningu zostáva menej ako 12 hodín. Zrušenie bude označené ako „Neskoré zrušenie“ a môže byť spoplatnené.")
      expect(response.body).to include("late_cancellation_acknowledged", "Potvrdiť zrušenie")

      patch booking_cancellation_path(booking), params: { late_cancellation_acknowledged: "true" }
      follow_redirect!
      expect(response.body).to include("Neskoré zrušenie", "klient")
      expect(booking.reload).to have_attributes(status: "cancelled", late_cancellation: true, cancelled_by_id: client.id)
    end

    it "requires the acknowledgement when the 12-hour boundary was crossed while the page was open" do
      get client_booking_path(booking)
      expect(response.body).not_to include("late-warning")

      travel_to local(date, "10:00") - 11.hours
      patch booking_cancellation_path(booking)

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Zrušenie bude označené ako „Neskoré zrušenie“", "Potvrdiť zrušenie")
      expect(booking.reload).to have_attributes(status: "confirmed", late_cancellation: false, cancelled_at: nil)
    end

    it "rejects a repeated cancellation and a cancellation after the start" do
      patch booking_cancellation_path(booking)
      patch booking_cancellation_path(booking)
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Rezervácia je už zrušená.")

      later = booking_for(trainer, date, "12:00", client: client)
      travel_to local(date, "12:00")
      patch booking_cancellation_path(later, late_cancellation_acknowledged: "true")
      expect(response).to have_http_status(:unprocessable_content)
      expect(later.reload.status).to eq("confirmed")
    end

    it "answers 404 for another client's booking and for a foreign booking" do
      other = booking_for(trainer, date, "12:00", client: other_client)
      foreign = create(:booking, trainer: other_trainer, client: foreign_client, starts_at: local(date, "13:00"))

      [ other, foreign ].each do |record|
        patch booking_cancellation_path(record, late_cancellation_acknowledged: "true")
        expect(response).to have_http_status(:not_found)
        expect(record.reload.status).to eq("confirmed")
      end
    end
  end

  it "redirects visitors to login and blocks a client deactivated while logged in (SPEC 6A.1)" do
    patch booking_cancellation_path(booking)
    expect(response).to redirect_to(new_user_session_path)

    sign_in client
    client.update!(active: false)
    patch booking_cancellation_path(booking)
    expect(response).to redirect_to(new_user_session_path)
    expect(booking.reload.status).to eq("confirmed")
  end

  it "answers a malformed parameter with 400" do
    sign_in trainer
    patch booking_cancellation_path(booking), params: { return_to: [ "/trainer/calendar" ] }

    expect(response).to have_http_status(:bad_request)
    expect(booking.reload.status).to eq("confirmed")
  end

  describe "forged edit requests (SPEC 18.1, DESIGN 5.5)" do
    it "has no route that changes time, client or status of a booking" do
      sign_in trainer
      other_booking_state = booking.attributes

      [ [ :patch, trainer_booking_path(booking) ], [ :put, trainer_booking_path(booking) ], [ :delete, trainer_booking_path(booking) ],
        [ :get, "/trainer/bookings/#{booking.id}/edit" ], [ :patch, "/bookings/#{booking.id}" ], [ :patch, client_booking_path(booking) ],
        [ :post, "/bookings/#{booking.id}/cancellation" ] ].each do |verb, path|
        send(verb, path, params: { starts_at: "2030-01-09 10:00", client_id: other_client.id, status: "cancelled" })
        expect(response.status).to be_in([ 403, 404 ])
      end
      expect(booking.reload.attributes).to eq(other_booking_state)
    end

    it "ignores forged status, marker, times, actor and client when cancelling" do
      sign_in client
      patch booking_cancellation_path(booking), params: { late_cancellation: "true", cancelled_by_id: trainer.id, cancelled_at: "2020-01-01 10:00",
        status: "confirmed", starts_at: "2030-01-09 10:00", client_id: other_client.id, trainer_id: other_trainer.id }

      expect(booking.reload).to have_attributes(status: "cancelled", late_cancellation: false, cancelled_by_id: client.id,
        client_id: client.id, trainer_id: trainer.id, starts_at: local(date, "10:00"), cancelled_at: Time.current)
    end

    it "does not let a forged marker parameter add a marker by hand" do
      sign_in trainer
      patch booking_cancellation_path(booking), params: { late_cancellation: "true" }
      expect(booking.reload.late_cancellation).to be(false)
      delete trainer_booking_late_cancellation_path(booking)
      expect(response).to have_http_status(:unprocessable_content)
      expect(booking.reload.late_cancellation).to be(false)
    end
  end

  describe "late cancellation marker removal (SPEC 15.2)" do
    let!(:marked) { create(:late_cancelled_booking, trainer: trainer, client: client, starts_at: local("2030-01-08", "10:00")) }

    it "lets the trainer remove the marker; both views update and the booking stays cancelled" do
      sign_in trainer
      get trainer_booking_path(marked, return_to: trainer_cancellations_path)
      expect(response.body).to include("Neskoré zrušenie", "Odstrániť označenie")

      delete trainer_booking_late_cancellation_path(marked, return_to: trainer_cancellations_path)
      expect(response).to have_http_status(:see_other)
      expect(response).to redirect_to(trainer_booking_path(marked, return_to: trainer_cancellations_path))
      follow_redirect!
      expect(response.body).to include("Označenie „Neskoré zrušenie“ bolo odstránené.", "Zrušená")
      expect(response.body).not_to include("Odstrániť označenie")
      expect(marked.reload).to have_attributes(late_cancellation: false, status: "cancelled", cancelled_by_id: client.id,
        cancelled_at: Time.utc(2030, 1, 1, 9, 0))

      get trainer_cancellations_path
      expect(response.body).not_to include("Neskoré zrušenie")
      get trainer_client_path(client, tab: "cancelled")
      expect(response.body).not_to include("Neskoré zrušenie")
      sign_in client
      get client_profile_path(tab: "cancelled")
      expect(response.body).to include("8. 1. 2030")
      expect(response.body).not_to include("Neskoré zrušenie")
      get client_booking_path(marked)
      expect(response.body).not_to include("Neskoré zrušenie")
    end

    it "renders the current state, not the stale one, when the marker removal fails" do
      sign_in trainer
      allow(Bookings::RemoveLateCancellation).to receive(:call).and_wrap_original do |original, **args|
        Booking.find(marked.id).update!(late_cancellation: false) # removed meanwhile, after the controller loaded it
        original.call(**args)
      end

      delete trainer_booking_late_cancellation_path(marked, return_to: trainer_cancellations_path)

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Rezervácia nemá označenie „Neskoré zrušenie“.", "Zrušená")
      expect(response.body).not_to include("Odstrániť označenie")
      expect(response.body).not_to include("data-kind=\"late-marker\"")
    end

    it "rejects the client with 403, a trainer of another client with 404, and a visitor with a redirect" do
      delete trainer_booking_late_cancellation_path(marked)
      expect(response).to redirect_to(new_user_session_path)

      sign_in client
      delete trainer_booking_late_cancellation_path(marked)
      expect(response).to have_http_status(:forbidden)

      sign_in other_trainer
      delete trainer_booking_late_cancellation_path(marked)
      expect(response).to have_http_status(:not_found)
      expect(marked.reload.late_cancellation).to be(true)
    end

    it "does not show the removal option to the client" do
      sign_in client
      get client_booking_path(marked)

      expect(response.body).to include("Neskoré zrušenie", "klient")
      expect(response.body).not_to include("Odstrániť označenie")
    end
  end

  describe "cancelled tabs and the cancellations overview (SPEC 20.1, 20.2)" do
    let!(:by_client) do
      create(:late_cancelled_booking, trainer: trainer, client: client, starts_at: local("2030-01-08", "10:00"),
        cancelled_at: Time.utc(2030, 1, 2, 8, 0))
    end
    let!(:by_trainer) do
      create(:cancelled_booking, trainer: trainer, client: other_client, starts_at: local("2030-01-09", "11:00"),
        cancelled_by: trainer, cancelled_at: Time.utc(2030, 1, 3, 8, 0))
    end
    let!(:foreign) do
      create(:cancelled_booking, trainer: other_trainer, client: foreign_client, starts_at: local("2030-01-10", "12:00"))
    end

    it "lists cancelled bookings of all own clients, most recently cancelled first, without foreign ones, and links the navigation item" do
      sign_in trainer
      get trainer_cancellations_path

      expect(response.body).to include("Zrušené rezervácie", "Anna Nováková", "Boris Kováč", "8. 1. 2030, 10:00–11:00", "9. 1. 2030, 11:00–12:00",
        "Zrušil: klient", "Zrušil: tréner", "2. 1. 2030, 09:00", "Neskoré zrušenie", %(href="#{trainer_cancellations_path}"))
      expect(response.body).not_to include("Cudzí Klient", "10. 1. 2030")
      expect(response.body.index("Boris Kováč")).to be < response.body.index("Anna Nováková")
      expect(response.body.scan("Neskoré zrušenie").size).to eq(1)
      expect(response.body).to include(trainer_booking_path(by_client, return_to: trainer_cancellations_path))
    end

    it "shows the empty message and is read-only" do
      Booking.cancelled.delete_all
      sign_in trainer
      get trainer_cancellations_path
      expect(response.body).to include("Žiadne zrušené rezervácie.")

      post trainer_cancellations_path
      expect(response.status).to be_in([ 404, 405 ])
    end

    it "is not available to a client (403) or a visitor" do
      get trainer_cancellations_path
      expect(response).to redirect_to(new_user_session_path)
      sign_in client
      get trainer_cancellations_path
      expect(response).to have_http_status(:forbidden)
    end

    it "shows the trainer one client's cancelled tab only" do
      sign_in trainer
      get trainer_client_path(client, tab: "cancelled")

      expect(response.body).to include("Zrušené", "Zrušil: klient", "8. 1. 2030, 10:00–11:00", "Neskoré zrušenie")
      expect(response.body).not_to include("9. 1. 2030", "Cudzí Klient")
      expect(response.body).not_to include("Klient nemá žiadne zrušené rezervácie.")

      get trainer_client_path(other_client, tab: "cancelled")
      expect(response.body).to include("Zrušil: tréner")
      expect(response.body).not_to include("Neskoré zrušenie")
    end

    it "shows the client only their own cancelled bookings with canceller and marker (SPEC 20.2)" do
      sign_in client
      get client_profile_path(tab: "cancelled")

      expect(response.body).to include("8. 1. 2030, 10:00–11:00", "Zrušil: klient", "Neskoré zrušenie")
      expect(response.body).not_to include("9. 1. 2030", "10. 1. 2030")

      sign_in other_client
      get client_profile_path(tab: "cancelled")
      expect(response.body).to include("Zrušil: tréner", "9. 1. 2030")
      expect(response.body).not_to include("Neskoré zrušenie", "8. 1. 2030")
    end

    it "shows the empty messages of the cancelled tabs" do
      quiet = create(:completed_client, trainer: trainer)
      sign_in trainer
      get trainer_client_path(quiet, tab: "cancelled")
      expect(response.body).to include("Klient nemá žiadne zrušené rezervácie.")

      sign_in quiet
      get client_profile_path(tab: "cancelled")
      expect(response.body).to include("Nemáte žiadne zrušené rezervácie.")
    end

    it "keeps the history after the released time is booked again (SPEC 20.1, 14.1)" do
      range_for(trainer, "2030-01-08", "08:00", "15:00")
      sign_in client
      post client_bookings_path, params: { date: "2030-01-08", start_time: "10:00" }
      expect(response).to have_http_status(:see_other)

      sign_in trainer
      get trainer_cancellations_path
      expect(response.body).to include("8. 1. 2030, 10:00–11:00", "Neskoré zrušenie")
      get trainer_calendar_path(date: "2030-01-08", view: "day")
      expect(response.body).to include("Anna Nováková")
      expect(Booking.where(client_id: client.id, starts_at: local("2030-01-08", "10:00")).pluck(:status)).to contain_exactly("cancelled", "confirmed")
    end

    it "treats an unknown tab as planned" do
      sign_in client
      get client_profile_path(tab: "other")

      expect(response.body).not_to include("Zrušil:")
    end
  end
end
