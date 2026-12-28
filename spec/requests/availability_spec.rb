require "rails_helper"

# SPEC 3.1-3.3, 4.1, 8.1 (availability parts), DESIGN.md 6.2, 6.6, 7.8.
RSpec.describe "Availability and calendars", type: :request do
  let(:trainer) { create(:trainer) }
  let(:other_trainer) { create(:trainer) }
  let(:date) { "2030-01-07" }

  before { travel_to local("2030-01-01", "12:00") }

  def times_of(range) = [ range.reload.starts_at, range.ends_at ].map { |t| t.in_time_zone.strftime("%H:%M") }

  describe "access" do
    it "redirects visitors to login and answers 403 for clients on every trainer route" do
      range = range_for(trainer, date, "08:00", "12:00")
      routes = [ [ :get, new_trainer_availability_range_path ], [ :post, trainer_availability_ranges_path ],
        [ :get, edit_trainer_availability_range_path(range) ], [ :patch, trainer_availability_range_path(range) ],
        [ :delete, trainer_availability_range_path(range) ], [ :post, trainer_availability_range_removals_path(range) ],
        [ :get, trainer_calendar_path ] ]
      routes.each do |verb, path|
        send(verb, path)
        expect(response).to redirect_to(new_user_session_path)
      end

      sign_in create(:completed_client, trainer: trainer)
      routes.each do |verb, path|
        send(verb, path, params: { date: date, start_time: "09:00", end_time: "10:00" })
        expect(response).to have_http_status(:forbidden)
      end
      expect(times_of(range)).to eq(%w[08:00 12:00])
    end

    it "answers 404 for another trainer's range on every record route and changes nothing" do
      foreign = range_for(other_trainer, date, "08:00", "12:00")
      sign_in trainer
      [ [ :get, edit_trainer_availability_range_path(foreign) ], [ :patch, trainer_availability_range_path(foreign) ],
        [ :delete, trainer_availability_range_path(foreign) ], [ :post, trainer_availability_range_removals_path(foreign) ] ].each do |verb, path|
        send(verb, path, params: { start_time: "09:00", end_time: "10:00" })
        expect(response).to have_http_status(:not_found)
      end
      expect(times_of(foreign)).to eq(%w[08:00 12:00])
    end
  end

  describe "creating availability (SPEC 3.1)" do
    before { sign_in trainer }

    it "shows the form prefilled with the requested date, and today for an invalid date" do
      get new_trainer_availability_range_path(date: date)
      expect(response.body).to include(%(value="#{date}"), "Nová dostupnosť", "Začiatok", "Koniec")
      get new_trainer_availability_range_path(date: "nonsense")
      expect(response).to have_http_status(:ok)
      expect(response.body).to include(%(value="#{Time.zone.today.iso8601}"))
    end

    it "saves a range and redirects to the calendar of that date, where it is shown" do
      post trainer_availability_ranges_path, params: { date: date, start_time: "08:00", end_time: "12:00" }

      expect(response).to have_http_status(:see_other)
      expect(response).to redirect_to(trainer_calendar_path(date: date))
      follow_redirect!
      expect(response.body).to include("Dostupnosť bola uložená.", "08:00–12:00")
    end

    it "re-renders with 422, field errors and kept input for invalid values" do
      post trainer_availability_ranges_path, params: { date: date, start_time: "08:15", end_time: "08:00" }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Čas musí byť na celú alebo polovicu hodiny.", "Koniec musí byť neskôr ako začiatok.", %(value="#{date}"))
      expect(AvailabilityRange.count).to eq(0)
    end

    it "identifies missing fields and rejects an overlap" do
      post trainer_availability_ranges_path, params: { date: "", start_time: "", end_time: "" }
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body.scan("Toto pole je povinné.").size).to eq(3)

      range_for(trainer, date, "08:00", "12:00")
      post trainer_availability_ranges_path, params: { date: date, start_time: "11:00", end_time: "13:00" }
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Dostupnosť sa prekrýva s inou dostupnosťou.")
    end

    it "always creates the range for the logged-in trainer, ignoring forged owner values" do
      post trainer_availability_ranges_path, params: { date: date, start_time: "08:00", end_time: "09:00",
                                                        trainer_id: other_trainer.id, availability_range: { trainer_id: other_trainer.id } }
      expect(AvailabilityRange.last.trainer_id).to eq(trainer.id)
    end

    it "answers 400 for malformed parameters" do
      post trainer_availability_ranges_path, params: { date: { a: "1" }, start_time: "08:00", end_time: "09:00" }
      expect(response).to have_http_status(:bad_request)
      post trainer_availability_ranges_path, params: { date: date, start_time: [ "08:00" ], end_time: "09:00" }
      expect(response).to have_http_status(:bad_request)
    end

    it "rejects a start in the past" do
      post trainer_availability_ranges_path, params: { date: "2029-12-31", start_time: "08:00", end_time: "09:00" }
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Začiatok nemôže byť v minulosti.")
    end
  end

  describe "editing and removing (SPEC 3.2, 3.3)" do
    before { sign_in trainer }

    let!(:range) { range_for(trainer, date, "08:00", "19:00") }

    it "shows the edit form with current values and the removal forms" do
      get edit_trainer_availability_range_path(range)
      expect(response.body).to include("Upraviť dostupnosť", "08:00–19:00", "Odstrániť časť", "Odstrániť celú dostupnosť")
    end

    it "updates the range and shows the new time in the calendar" do
      patch trainer_availability_range_path(range), params: { start_time: "09:00", end_time: "18:00" }
      expect(response).to redirect_to(trainer_calendar_path(date: date))
      expect(times_of(range)).to eq(%w[09:00 18:00])
    end

    it "blocks an update over a booking with 422, listing the booking, and changes nothing" do
      client = create(:completed_client, trainer: trainer, name: "Eva Nováková")
      booking_for(trainer, date, "17:30", client: client, created_by: client)
      patch trainer_availability_range_path(range), params: { start_time: "08:00", end_time: "17:00" }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Zmena by ovplyvnila potvrdené rezervácie.", "7. 1. 2030, 17:30–18:30, Eva Nováková")
      expect(times_of(range)).to eq(%w[08:00 19:00])
    end

    it "removes an inner part and splits the range" do
      post trainer_availability_range_removals_path(range), params: { start_time: "12:00", end_time: "13:00" }
      expect(response).to redirect_to(trainer_calendar_path(date: date))
      expect(trainer.availability_ranges.order(:starts_at).map { |r| times_of(r) }).to eq([ %w[08:00 12:00], %w[13:00 19:00] ])
      follow_redirect!
      expect(response.body).to include("Dostupnosť bola odstránená.")
    end

    it "shows removal errors next to the removal fields" do
      post trainer_availability_range_removals_path(range), params: { start_time: "12:10", end_time: "13:00" }
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Čas musí byť na celú alebo polovicu hodiny.")
    end

    it "does not remove the range when the part form is submitted empty" do
      post trainer_availability_range_removals_path(range), params: { start_time: "", end_time: "" }
      expect(response).to have_http_status(:unprocessable_content)
      post trainer_availability_range_removals_path(range)
      expect(response).to have_http_status(:unprocessable_content)
      expect(AvailabilityRange.count).to eq(1)
      expect(times_of(range)).to eq(%w[08:00 19:00])
    end

    it "removes the whole range with DELETE" do
      delete trainer_availability_range_path(range)
      expect(response).to have_http_status(:see_other)
      expect(AvailabilityRange.count).to eq(0)
    end

    it "blocks removal of a whole range with a booking and lists it" do
      booking_for(trainer, date, "10:00")
      delete trainer_availability_range_path(range)
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("7. 1. 2030, 10:00–11:00")
      expect(AvailabilityRange.count).to eq(1)
    end

    it "explains that an elapsed range cannot be changed, and rejects the change" do
      travel_to local(date, "20:00")
      get edit_trainer_availability_range_path(range)
      expect(response.body).to include("Táto dostupnosť už uplynula")
      expect(response.body).not_to include("Odstrániť celú dostupnosť")
      patch trainer_availability_range_path(range), params: { start_time: "08:00", end_time: "20:00" }
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Uplynutú dostupnosť nemožno zmeniť.")
    end

    it "hides whole removal and locks the start for a range in progress" do
      travel_to local(date, "10:00")
      get edit_trainer_availability_range_path(range)
      expect(response.body).not_to include("Odstrániť celú dostupnosť")
      expect(response.body).to include("Dostupnosť už prebieha")
      delete trainer_availability_range_path(range)
      expect(response).to have_http_status(:unprocessable_content)
      expect(AvailabilityRange.count).to eq(1)
    end
  end

  describe "trainer calendar (SPEC 4.1, DESIGN.md 7.8)" do
    before { sign_in trainer }

    let(:client) { create(:completed_client, trainer: trainer, name: "Eva Nováková") }

    it "shows own availability and confirmed bookings, also outside availability, with names and times" do
      range_for(trainer, date, "08:00", "12:00")
      booking_for(trainer, date, "09:00", client: client)
      booking_for(trainer, date, "15:30", client: client)
      get trainer_calendar_path(date: date, view: "day")

      expect(response.body).to include("08:00–12:00", "Eva Nováková", "09:00–10:00", "15:30–16:30", "7. 1. 2030")
      expect(response.body.scan('data-kind="booking"').size).to eq(2)
      expect(response.body.scan('data-kind="availability"').size).to eq(1)
    end

    it "does not show cancelled bookings or another trainer's data" do
      other_client = create(:completed_client, trainer: other_trainer, name: "Cudzí Klient")
      booking_for(other_trainer, date, "09:00", client: other_client)
      range_for(other_trainer, date, "13:00", "14:00")
      create(:cancelled_booking, trainer: trainer, client: client, starts_at: local(date, "10:00"))
      get trainer_calendar_path(date: date, view: "day")

      expect(response.body).not_to include("Cudzí Klient", "13:00–14:00", "Eva Nováková")
      expect(response.body).not_to include('data-kind="booking"')
    end

    it "shows the week from Monday to Sunday with navigation that keeps the view" do
      range_for(trainer, "2030-01-07", "08:00", "09:00")
      range_for(trainer, "2030-01-13", "10:00", "11:00")
      range_for(trainer, "2030-01-14", "12:00", "13:00")
      get trainer_calendar_path(date: "2030-01-09", view: "week")

      expect(response.body).to include("08:00–09:00", "10:00–11:00", "7. 1. 2030 – 13. 1. 2030", 'data-view-chosen="true"')
      expect(response.body).not_to include("12:00–13:00")
      expect(response.body.scan(/data-date="2030-01-\d\d"/).size).to eq(7)
      expect(response.body).to include("date=2030-01-16&amp;view=week", "date=2030-01-02&amp;view=week")
    end

    it "shows a booking crossing midnight on both days in day and week views" do
      booking_for(trainer, date, "23:30", client: client)
      get trainer_calendar_path(date: date, view: "day")
      expect(response.body).to include("23:30–00:30")
      get trainer_calendar_path(date: "2030-01-08", view: "day")
      expect(response.body).to include("23:30–00:30", "Eva Nováková")
      get trainer_calendar_path(date: date, view: "week")
      expect(response.body.scan("23:30–00:30").size).to eq(2)
    end

    it "falls back to today and the day view for invalid parameters, marking the view as not chosen" do
      get trainer_calendar_path(date: "bad", view: "month")
      expect(response).to have_http_status(:ok)
      expect(response.body).to include('data-view-chosen="false"', 'data-calendar="day"', Time.zone.today.then { |d| "#{d.day}. #{d.month}. #{d.year}" })
      get trainer_calendar_path(date: [ "x" ], view: { a: 1 })
      expect(response).to have_http_status(:bad_request)
    end

    it "remembers the last valid view and treats it as chosen; logout forgets it (§6.6)" do
      get trainer_calendar_path(date: date)
      expect(response.body).to include('data-view-chosen="false"', 'data-calendar="day"')

      get trainer_calendar_path(date: date, view: "week")
      get trainer_calendar_path(date: date)
      expect(response.body).to include('data-view-chosen="true"', 'data-calendar="week"')
      get trainer_calendar_path(date: date, view: "month")
      expect(response.body).to include('data-view-chosen="true"', 'data-calendar="week"')

      get trainer_calendar_path(date: date, view: "day")
      get trainer_calendar_path
      expect(response.body).to include('data-view-chosen="true"', 'data-calendar="day"')

      delete destroy_user_session_path
      sign_in trainer
      get trainer_calendar_path
      expect(response.body).to include('data-view-chosen="false"', 'data-calendar="day"')
    end

    %w[week day].each do |view|
      it "keeps the #{view} view and shows the flash after saving availability" do
        get trainer_calendar_path(date: date, view: view)
        post trainer_availability_ranges_path, params: { date: date, start_time: "08:00", end_time: "12:00" }
        follow_redirect!

        expect(response.body).to include("Dostupnosť bola uložená.", %(data-calendar="#{view}"), 'data-view-chosen="true"')
      end
    end

    it "shows past dates, with elapsed availability visible but not editable" do
      past = range_for(trainer, date, "08:00", "12:00")
      travel_to local(date, "13:00")
      get trainer_calendar_path(date: date, view: "day")

      expect(response.body).to include("08:00–12:00", 'data-state="elapsed"')
      expect(response.body).not_to include(edit_trainer_availability_range_path(past))
    end

    it "links open availability to its edit form" do
      open = range_for(trainer, date, "08:00", "12:00")
      get trainer_calendar_path(date: date, view: "day")
      expect(response.body).to include(edit_trainer_availability_range_path(open), "Pridať", "Dostupnosť", "Rezervácia")
    end

    it "shows times in Europe/Bratislava on a summer date" do
      range_for(trainer, "2030-07-08", "09:00", "10:00")
      get trainer_calendar_path(date: "2030-07-08", view: "day")
      expect(response.body).to include("09:00–10:00")
    end
  end

  describe "client calendar (SPEC 8.1)" do
    let(:client) { create(:completed_client, trainer: trainer) }

    before { sign_in client }

    it "shows available times of the own trainer with start and end" do
      range_for(trainer, date, "08:00", "10:00")
      range_for(other_trainer, date, "14:00", "16:00")
      get client_calendar_path(date: date)

      expect(response.body).to include("08:00–09:00", "08:30–09:30", "09:00–10:00")
      expect(response.body).not_to include("14:00–15:00")
      expect(response.body).not_to include("Na tento deň nie sú dostupné žiadne termíny")
    end

    it "reflects an edited range in the client's available times (SPEC 3.2)" do
      range = range_for(trainer, date, "08:00", "10:00")
      sign_in trainer
      patch trainer_availability_range_path(range), params: { start_time: "09:00", end_time: "12:00" }
      expect(response).to have_http_status(:see_other)

      sign_in client
      get client_calendar_path(date: date)
      expect(response.body).to include("09:00–10:00", "11:00–12:00")
      expect(response.body).not_to include("08:00–09:00")
    end

    it "shows the exact empty-state text" do
      get client_calendar_path(date: date)
      expect(response.body).to include("Na tento deň nie sú dostupné žiadne termíny")
    end

    it "hides blocked times and other clients' data, and shows own sessions distinctly" do
      range_for(trainer, date, "08:00", "13:00")
      other_client = create(:completed_client, trainer: trainer, name: "Cudzí Klient")
      booking_for(trainer, date, "10:00", client: other_client)
      booking_for(trainer, date, "12:00", client: client)
      get client_calendar_path(date: date)

      expect(response.body).not_to include("Cudzí Klient", "10:00–11:00", "10:30–11:30", "09:30–10:30", "12:00–13:00 ")
      expect(response.body).to include('data-kind="own-session"')
      expect(response.body.scan('data-kind="own-session"').size).to eq(1)
      expect(response.body).to include("08:00–09:00", "09:00–10:00", "11:00–12:00")
    end

    it "applies the 6 hour notice and falls back to today for an invalid date" do
      range_for(trainer, date, "08:00", "10:00")
      travel_to local(date, "03:00")
      get client_calendar_path(date: date)
      expect(response.body).not_to include("08:00–09:00", "08:30–09:30")
      expect(response.body).to include("09:00–10:00")
      get client_calendar_path(date: "bad")
      expect(response).to have_http_status(:ok)
    end

    it "keeps the client out of the trainer area and every availability form" do
      get new_trainer_availability_range_path
      expect(response).to have_http_status(:forbidden)
    end
  end
end
