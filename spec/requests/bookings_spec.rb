require "rails_helper"

# SPEC 4.1, 4.2, 5.1, 9.1, 10.1, 10.2 (display parts), 6A.1, 6A.2; DESIGN.md 5.5, 6.2, 6.4, 6.6.
RSpec.describe "Bookings", type: :request do
  let(:trainer) { create(:trainer) }
  let(:other_trainer) { create(:trainer) }
  let(:client) { create(:completed_client, trainer: trainer, name: "Anna Nováková") }
  let(:other_client) { create(:completed_client, trainer: trainer, name: "Boris Kováč") }
  let(:foreign_client) { create(:completed_client, trainer: other_trainer) }
  let(:date) { "2030-01-07" }

  before do
    travel_to local("2030-01-01", "12:00")
    range_for(trainer, date, "08:00", "15:00")
  end

  describe "access" do
    it "redirects visitors to login on every booking route" do
      booking = booking_for(trainer, date, "10:00", client: client)
      [ [ :get, new_trainer_booking_path ], [ :post, trainer_bookings_path ], [ :get, trainer_booking_path(booking) ],
        [ :get, new_client_booking_path ], [ :post, client_bookings_path ], [ :get, client_booking_path(booking) ],
        [ :get, client_profile_path ] ].each do |verb, path|
        send(verb, path)
        expect(response).to redirect_to(new_user_session_path)
      end
    end

    it "answers 403 for a client on trainer routes and for a trainer on client routes" do
      booking = booking_for(trainer, date, "10:00", client: client)
      sign_in client
      [ [ :get, new_trainer_booking_path ], [ :post, trainer_bookings_path ], [ :get, trainer_booking_path(booking) ] ].each do |verb, path|
        send(verb, path)
        expect(response).to have_http_status(:forbidden)
      end
      sign_out client

      sign_in trainer
      [ [ :get, new_client_booking_path ], [ :post, client_bookings_path ], [ :get, client_booking_path(booking) ],
        [ :get, client_profile_path ] ].each do |verb, path|
        send(verb, path)
        expect(response).to have_http_status(:forbidden)
      end
      expect(Booking.count).to eq(1)
    end

    it "answers 404 for a foreign booking on both detail routes (SPEC 10.2, 16.1)" do
      foreign = create(:booking, trainer: other_trainer, client: foreign_client)
      own_other = booking_for(trainer, date, "10:00", client: other_client)

      sign_in trainer
      get trainer_booking_path(foreign)
      expect(response).to have_http_status(:not_found)

      sign_in client
      get client_booking_path(own_other)
      expect(response).to have_http_status(:not_found)
      get client_booking_path(foreign)
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "trainer booking form (SPEC 5.1)" do
    before { sign_in trainer }

    it "lists only own active, completed clients and prefills date and start time" do
      create(:deactivated_client, trainer: trainer, name: "Neaktívny Klient")
      create(:incomplete_client, trainer: trainer, name: "Nepozvaný Klient")
      other_client
      foreign_client.update!(name: "Cudzí Klient")

      get new_trainer_booking_path(date: date, start_time: "10:30")

      expect(response.body).to include("Nová rezervácia", "Boris Kováč", %(value="#{date}"), %(<option selected="selected" value="10:30">))
      expect(response.body).not_to include("Neaktívny Klient", "Nepozvaný Klient", "Cudzí Klient")
      expect(response.body).to include("session-end")
      expect(response.body).to include("11:30")
    end

    it "creates a booking, redirects to its details and shows it in the calendar (SPEC 4.1)" do
      post trainer_bookings_path, params: { client_id: client.id, date: date, start_time: "10:00" }

      booking = Booking.last
      expect(response).to have_http_status(:see_other)
      expect(response).to redirect_to(trainer_booking_path(booking, return_to: trainer_calendar_path(date: date)))
      follow_redirect!
      expect(response.body).to include("Rezervácia bola potvrdená.", "Anna Nováková", "10:00–11:00", "Potvrdená", "7. 1. 2030")

      get trainer_calendar_path(date: date, view: "day")
      expect(response.body).to include("Anna Nováková", "10:00–11:00")
      expect(response.body).to include(trainer_booking_path(booking, return_to: trainer_calendar_path(date: date, view: "day")).gsub("&", "&amp;"))
    end

    it "ignores forged values for creator, status, end, marker and trainer (§5.5)" do
      post trainer_bookings_path, params: { client_id: client.id, date: date, start_time: "10:00", created_by_id: client.id,
        status: "cancelled", ends_at: "2030-01-07 20:00", late_cancellation: "true", trainer_id: other_trainer.id,
        cancelled_by_id: client.id }

      expect(Booking.last).to have_attributes(created_by_id: trainer.id, status: "confirmed", trainer_id: trainer.id,
        late_cancellation: false, cancelled_by_id: nil, ends_at: local(date, "11:00"))
    end

    it "books outside availability and with short notice, also across midnight" do
      post trainer_bookings_path, params: { client_id: client.id, date: date, start_time: "23:30" }
      expect(response).to have_http_status(:see_other)
      expect(Booking.last.ends_at).to eq(local("2030-01-08", "00:30"))

      get trainer_calendar_path(date: "2030-01-08", view: "day")
      expect(response.body).to include("Anna Nováková", "23:30–00:30")
    end

    it "names the missing fields and creates nothing" do
      post trainer_bookings_path, params: { client_id: "", date: "", start_time: "" }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body.scan("Toto pole je povinné.").size).to eq(3)
      expect(Booking.count).to eq(0)
    end

    it "keeps the input after an error" do
      post trainer_bookings_path, params: { client_id: client.id, date: date, start_time: "10:15" }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Čas musí byť na celú alebo polovicu hodiny.", %(value="#{date}"))
      expect(response.body).to match(/<option selected="selected" value="#{client.id}">/)
    end

    it "rejects a start in the past and the exact start" do
      travel_to local(date, "10:00")
      post trainer_bookings_path, params: { client_id: client.id, date: date, start_time: "10:00" }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Začiatok tréningu musí byť v budúcnosti.")
      expect(Booking.count).to eq(0)
    end

    it "answers a taken time with 409 and 'no longer available'" do
      booking_for(trainer, date, "10:00", client: other_client)
      post trainer_bookings_path, params: { client_id: client.id, date: date, start_time: "10:30" }

      expect(response).to have_http_status(:conflict)
      expect(response.body).to include("Tento termín už nie je dostupný.")
      expect(Booking.count).to eq(1)
    end

    it "answers a foreign, nonexistent, deactivated or incomplete client identically with 422 (D11)" do
      bodies = [ foreign_client.id, 999_999, create(:deactivated_client, trainer: trainer).id,
        create(:incomplete_client, trainer: trainer).id ].map do |id|
        post trainer_bookings_path, params: { client_id: id, date: date, start_time: "10:00" }
        expect(response).to have_http_status(:unprocessable_content)
        response.body.scan("Pre tohto klienta nemožno vytvoriť rezerváciu.").size
      end

      expect(bodies).to all(eq(1))
      expect(Booking.count).to eq(0)
    end

    it "answers malformed parameters with 400 and reactivated clients can be booked (SPEC 6A.2)" do
      post trainer_bookings_path, params: { client_id: { a: 1 }, date: date, start_time: "10:00" }
      expect(response).to have_http_status(:bad_request)

      deactivated = create(:deactivated_client, trainer: trainer)
      deactivated.update!(active: true)
      post trainer_bookings_path, params: { client_id: deactivated.id, date: date, start_time: "10:00" }
      expect(response).to have_http_status(:see_other)
    end
  end

  describe "client booking summary and confirmation (SPEC 9.1)" do
    before { sign_in client }

    it "shows a read-only summary without a warning when there are at least 12 hours" do
      get new_client_booking_path(date: date, start_time: "10:00")

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Zhrnutie rezervácie", trainer.name, "7. 1. 2030", "10:00–11:00", "Potvrdiť rezerváciu", "Späť")
      expect(response.body).not_to include("Neskoré zrušenie")
      expect(response.body).not_to include("late_cancellation_acknowledged")
      expect(Booking.count).to eq(0)
    end

    it "shows the warning below 12 hours, with the acknowledgement in the form" do
      travel_to local(date, "00:00")
      get new_client_booking_path(date: date, start_time: "11:30")

      expect(response.body).to include("Tréning začína o menej ako 12 hodín. Ak ho zrušíte, zrušenie bude označené ako „Neskoré zrušenie“ a môže byť spoplatnené.")
      expect(response.body).to include("late_cancellation_acknowledged")
      expect(Booking.count).to eq(0)
    end

    it "creates the booking, redirects to its details and shows it as confirmed in the overview (SPEC 10.1)" do
      post client_bookings_path, params: { date: date, start_time: "10:00" }

      booking = Booking.last
      expect(response).to have_http_status(:see_other)
      expect(response).to redirect_to(client_booking_path(booking, return_to: client_calendar_path(date: date)))
      follow_redirect!
      expect(response.body).to include("Rezervácia bola potvrdená.", "10:00–11:00", "Potvrdená")
      expect(booking).to have_attributes(client_id: client.id, trainer_id: trainer.id, created_by_id: client.id, late_cancellation: false)

      get client_profile_path
      expect(response.body).to include("7. 1. 2030, 10:00–11:00", "Potvrdená")
    end

    it "requires the acknowledgement below 12 hours and creates nothing without it (R3)" do
      travel_to local(date, "00:00")
      post client_bookings_path, params: { date: date, start_time: "11:30" }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Neskoré zrušenie", "Potvrdiť rezerváciu")
      expect(Booking.count).to eq(0)

      post client_bookings_path, params: { date: date, start_time: "11:30", late_cancellation_acknowledged: "true" }
      expect(response).to have_http_status(:see_other)
      expect(Booking.last.late_cancellation).to be(false)
    end

    it "ignores a client_id, creator and trainer sent by the client (§5.5)" do
      post client_bookings_path, params: { date: date, start_time: "10:00", client_id: other_client.id,
        created_by_id: trainer.id, trainer_id: other_trainer.id, status: "cancelled", late_cancellation: "true" }

      expect(Booking.last).to have_attributes(client_id: client.id, created_by_id: client.id, trainer_id: trainer.id,
        status: "confirmed", late_cancellation: false)
    end

    it "answers a taken time with 409, the message and the refreshed available times" do
      booking_for(trainer, date, "10:00", client: other_client)
      post client_bookings_path, params: { date: date, start_time: "10:00" }

      expect(response).to have_http_status(:conflict)
      expect(response.body).to include("Tento termín už nie je dostupný.", "Dostupné termíny", "08:00–09:00")
      expect(response.body).not_to include("10:00–11:00", "09:30–10:30")
      expect(Booking.count).to eq(1)
    end

    it "rejects a time that is no longer within availability and short notice, creating nothing" do
      post client_bookings_path, params: { date: date, start_time: "16:00" }
      expect(response).to have_http_status(:conflict)

      travel_to local(date, "05:00")
      post client_bookings_path, params: { date: date, start_time: "10:00", late_cancellation_acknowledged: "true" }
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Tréning si možno rezervovať najneskôr 6 hodín pred začiatkom.")
      expect(Booking.count).to eq(0)
    end

    it "answers missing or invalid date and time on the summary with an error, not a 500" do
      get new_client_booking_path
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Toto pole je povinné.")
      get new_client_booking_path(date: "2030-13-40", start_time: "10:00")
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "offers the times as links to the summary and own sessions as links to details" do
      own = booking_for(trainer, date, "13:00", client: client)
      get client_calendar_path(date: date)

      expect(response.body).to include(CGI.escapeHTML(new_client_booking_path(date: date, start_time: "08:00")))
      expect(response.body).to include(client_booking_path(own, return_to: client_calendar_path(date: date)).gsub("&", "&amp;"))
    end

    it "blocks a deactivated client with the login rejection and creates nothing (SPEC 6A.1)" do
      client.update!(active: false)
      post client_bookings_path, params: { date: date, start_time: "10:00" }

      expect(response).to redirect_to(new_user_session_path)
      expect(Booking.count).to eq(0)
    end
  end

  describe "booking details and return navigation (SPEC 4.2, 10.2)" do
    let!(:booking) { booking_for(trainer, date, "10:00", client: client) }

    it "shows the trainer client, date, start-end and status, and returns to the calendar date" do
      sign_in trainer
      back = trainer_calendar_path(date: date, view: "week")
      get trainer_booking_path(booking, return_to: back)

      expect(response.body).to include("Anna Nováková", "7. 1. 2030", "10:00–11:00", "Potvrdená")
      expect(response.body).to include(%(href="#{CGI.escapeHTML(back)}"))
      expect(response.body).to include("Zrušiť rezerváciu")
    end

    it "shows the client its own booking and no edit option" do
      sign_in client
      get client_booking_path(booking, return_to: client_profile_path(tab: "past"))

      expect(response.body).to include(trainer.name, "7. 1. 2030", "10:00–11:00", "Potvrdená", %(href="#{client_profile_path(tab: 'past')}"))
      expect(response.body).not_to include("Upraviť")
    end

    it "accepts only internal paths of the own area as return_to (§5.7)" do
      sign_in trainer
      [ "https://evil.example/", "//evil.example/trainer/", "/client/calendar", "/trainer/../admin", "javascript:alert(1)",
        "/trainer/\\evil", "/trainer/%2e%2e/client/calendar", "/trainer/%2E%2E/client/calendar",
        "/trainer/%2e%2e%2fclient/calendar", "/trainer/..%2Fclient/calendar", "/trainer/%2e/calendar",
        "/trainer/..#x", "/trainer/%2e%2e#x", "/trainer/%5cevil", "/trainer/calendar%0d%0aSet-Cookie:x" ].each do |bad|
        get trainer_booking_path(booking, return_to: bad)
        expect(response).to have_http_status(:ok)
        expect(response.body).to include(%(href="#{trainer_calendar_path}"))
      end

      get trainer_booking_path(booking, return_to: [ "/trainer/calendar" ])
      expect(response).to have_http_status(:bad_request)

      sign_in client
      get client_booking_path(booking, return_to: trainer_calendar_path)
      expect(response.body).to include(%(href="#{client_calendar_path}"))
    end
  end

  describe "overview tabs (SPEC 10.1)" do
    let!(:future_late) { booking_for(trainer, date, "12:00", client: client) }
    let!(:future_soon) { booking_for(trainer, date, "09:00", client: client) }
    let!(:past_old) { create(:booking, trainer: trainer, client: client, starts_at: local("2029-12-20", "10:00")) }
    let!(:past_recent) { create(:booking, trainer: trainer, client: client, starts_at: local("2029-12-30", "10:00")) }
    let!(:cancelled) { create(:cancelled_booking, trainer: trainer, client: client, starts_at: local("2030-01-08", "10:00")) }
    let!(:foreign_booking) { booking_for(trainer, date, "13:00", client: other_client) }

    def order_in_body(*texts) = texts.map { |text| response.body.index(text) }

    it "shows the client's planned bookings soonest first, then past bookings most recent first, without cancelled or foreign ones" do
      sign_in client
      get client_profile_path

      expect(response.body).to include("Môj profil", client.email, "Naplánované", "Minulé")
      expect(response.body).not_to include("Zrušil:")
      positions = order_in_body("7. 1. 2030, 09:00", "7. 1. 2030, 12:00")
      expect(positions).to eq(positions.sort)
      expect(response.body).not_to include("8. 1. 2030", "13:00–14:00", "30. 12. 2029")

      get client_profile_path(tab: "past")
      positions = order_in_body("30. 12. 2029", "20. 12. 2029")
      expect(positions).to eq(positions.sort)
      expect(response.body).not_to include("7. 1. 2030")
    end

    it "keeps a session in progress planned until it ends, then moves it to past" do
      sign_in client
      travel_to local(date, "09:30")
      get client_profile_path
      expect(response.body).to include("7. 1. 2030, 09:00–10:00")

      travel_to local(date, "10:00")
      get client_profile_path
      expect(response.body).not_to include("7. 1. 2030, 09:00–10:00")
      get client_profile_path(tab: "past")
      expect(response.body).to include("7. 1. 2030, 09:00–10:00")
    end

    it "falls back to planned for an invalid tab and shows empty messages" do
      lonely = create(:completed_client, trainer: trainer)
      sign_in lonely
      get client_profile_path(tab: "nonsense")
      expect(response.body).to include("Nemáte žiadne naplánované rezervácie.")
      get client_profile_path(tab: "past")
      expect(response.body).to include("Nemáte žiadne minulé rezervácie.")
    end

    it "shows the trainer one client's tabs on the client details, with details links and return_to" do
      sign_in trainer
      get trainer_client_path(client)

      expect(response.body).to include("Naplánované", "Minulé", "7. 1. 2030, 09:00–10:00", "7. 1. 2030, 12:00–13:00")
      expect(response.body).not_to include("13:00–14:00", "8. 1. 2030")
      expect(response.body).to include(trainer_booking_path(future_soon, return_to: trainer_client_path(client, tab: "planned")).gsub("&", "&amp;"))

      get trainer_client_path(client, tab: "past")
      expect(response.body).to include("30. 12. 2029, 10:00–11:00", "20. 12. 2029, 10:00–11:00")
      get trainer_client_path(other_client, tab: "past")
      expect(response.body).to include("Klient nemá žiadne minulé rezervácie.")
    end

    it "keeps the history of a deactivated client visible to the trainer (SPEC 6A.1)" do
      sign_in trainer
      past_old.update!(starts_at: local("2029-12-20", "10:00"))
      client.update!(active: false)
      get trainer_client_path(client, tab: "past")
      expect(response.body).to include("Neaktívny", "20. 12. 2029, 10:00–11:00")
    end
  end

  describe "blocked messages link to booking details (§6.4)" do
    before { sign_in trainer }

    it "links each affected booking when deactivation is blocked (SPEC 6A.1)" do
      booking = booking_for(trainer, date, "10:00", client: client)
      patch trainer_client_activation_path(client), params: { active: "false" }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Klienta nemožno deaktivovať")
      expect(response.body).to include(trainer_booking_path(booking, return_to: trainer_client_path(client)).gsub("&", "&amp;"))
      expect(client.reload).to be_active
    end

    it "links each affected booking when an availability change or removal is blocked" do
      range = AvailabilityRange.find_by!(trainer_id: trainer.id)
      booking = booking_for(trainer, date, "10:00", client: client)

      patch trainer_availability_range_path(range), params: { start_time: "11:00", end_time: "15:00" }
      expect(response).to have_http_status(:unprocessable_content)
      link = trainer_booking_path(booking, return_to: edit_trainer_availability_range_path(range)).gsub("&", "&amp;")
      expect(response.body).to include(link, "Anna Nováková")

      delete trainer_availability_range_path(range)
      expect(response.body).to include(link)

      post trainer_availability_range_removals_path(range), params: { start_time: "10:00", end_time: "11:00" }
      expect(response.body).to include(link)
    end
  end
end
