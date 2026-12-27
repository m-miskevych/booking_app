require "rails_helper"

# SPEC 2.1, 2.4, 6A.1, 6A.2 and the client part of 16.1 (DESIGN.md 6.2, 7.7).
RSpec.describe "Client management", type: :request do
  let(:trainer) { create(:trainer) }
  let(:other_trainer) { create(:trainer) }
  let!(:own) { create(:incomplete_client, trainer: trainer, name: "Eva Nováková", email: "eva@example.com") }
  let!(:foreign) { create(:incomplete_client, trainer: other_trainer, name: "Cudzí Klient", email: "cudzi@example.com") }

  def client_params(**attrs) = { user: { name: "Jana Nová", email: "jana@example.com" }.merge(attrs) }

  context "when not logged in or in the wrong area" do
    it "redirects visitors to login and answers 403 for clients" do
      get trainer_clients_path
      expect(response).to redirect_to(new_user_session_path)
      post trainer_clients_path, params: client_params
      expect(response).to redirect_to(new_user_session_path)

      sign_in create(:completed_client, trainer: trainer)
      [ [ :get, trainer_clients_path ], [ :get, new_trainer_client_path ], [ :get, trainer_client_path(own) ],
        [ :post, trainer_clients_path ], [ :patch, trainer_client_path(own) ],
        [ :post, trainer_client_invitation_path(own) ], [ :patch, trainer_client_activation_path(own) ] ].each do |verb, path|
        send(verb, path, params: client_params.merge(active: "false"))
        expect(response).to have_http_status(:forbidden)
      end
      expect(own.reload).to be_active
    end
  end

  context "when logged in as a trainer" do
    before { sign_in trainer }

    it "lists only own clients with activity and invitation state" do
      create(:deactivated_client, trainer: trainer, name: "Neaktívna Osoba")
      get trainer_clients_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Eva Nováková", "eva@example.com", "Pozvánka neodoslaná", "Aktívny", "Neaktívny",
        "Neaktívna Osoba", "Účet vytvorený", "Pridať klienta")
      expect(response.body).not_to include("Cudzí Klient")
    end

    it "shows an empty-state message" do
      sign_in other_trainer
      User.where(trainer_id: other_trainer.id).delete_all
      get trainer_clients_path

      expect(response.body).to include("Zatiaľ nemáte žiadnych klientov.")
    end

    it "creates a client of the logged-in trainer and shows it with 'not sent' (SPEC 2.1)" do
      ActionMailer::Base.deliveries.clear

      expect { post trainer_clients_path, params: client_params }.to change(User, :count).by(1)

      client = User.find_by!(email: "jana@example.com")
      expect(response).to have_http_status(:see_other)
      expect(response).to redirect_to(trainer_client_path(client))
      expect(client).to have_attributes(role: "client", trainer_id: trainer.id, active: true)
      expect(ActionMailer::Base.deliveries).to be_empty
      follow_redirect!
      expect(response.body).to include("Klient bol pridaný.", "Pozvánka neodoslaná", "Poslať pozvánku")
    end

    it "ignores forged role, trainer, activity, status and invitation values on create (5.5)" do
      post trainer_clients_path, params: { user: {
        name: "Jana", email: "jana@example.com", role: "trainer", trainer_id: other_trainer.id, active: "false",
        invitation_accepted_at: Time.current.iso8601, invited_by_id: other_trainer.id, password: "Heslo-12345678"
      } }

      client = User.find_by!(email: "jana@example.com")
      expect(client).to have_attributes(role: "client", trainer_id: trainer.id, active: true, invitation_accepted_at: nil,
        invited_by_id: nil, encrypted_password: "")
    end

    it "rejects invalid input with 422, keeps the input and creates nothing" do
      expect { post trainer_clients_path, params: client_params(name: "", email: "bad") }.not_to change(User, :count)

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Meno je povinné.", "E-mail nie je platný.", "bad")
      expect(response.body).not_to include("Email ")
    end

    it "rejects a duplicate email of any user with 422" do
      expect { post trainer_clients_path, params: client_params(email: "CUDZI@example.com") }.not_to change(User, :count)

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Tento e-mail už existuje.")
    end

    it "answers 400 for a malformed user parameter" do
      post trainer_clients_path, params: { user: "foo" }
      expect(response).to have_http_status(:bad_request)
      patch trainer_client_path(own), params: { user: "foo" }
      expect(response).to have_http_status(:bad_request)
    end

    it "shows details with email, activity, invitation state and actions" do
      get trainer_client_path(own)

      expect(response.body).to include("Eva Nováková", "eva@example.com", "Aktívny", "Pozvánka neodoslaná",
        "Upraviť", "Poslať pozvánku", "Deaktivovať")
      expect(response.body).not_to include("Poslať pozvánku znova")
    end

    it "shows the validity of a sent invitation and the resend action for an expired one" do
      freeze_time do
        invite_and_get_token(own)
        get trainer_client_path(own)
        expect(response.body).to include("Pozvánka odoslaná, platná do #{I18n.l(3.days.from_now, format: :local)}")
        expect(response.body).not_to include("Poslať pozvánku")

        travel 3.days
        get trainer_client_path(own)
        expect(response.body).to include("Pozvánka vypršala", "Poslať pozvánku znova")
      end
    end

    it "offers no invitation action for a deactivated or completed client" do
      get trainer_client_path(create(:deactivated_client, trainer: trainer))
      expect(response.body).to include("Aktivovať")
      expect(response.body).not_to include("Poslať pozvánku")

      own.update!(active: false)
      get trainer_client_path(own)
      expect(response.body).not_to include("Poslať pozvánku")
    end

    it "edits name and email (SPEC 2.4) and ignores forged fields" do
      patch trainer_client_path(own), params: { user: {
        name: "Nové Meno", email: "NOVY@example.com", role: "trainer", trainer_id: other_trainer.id, active: "false"
      } }

      expect(response).to redirect_to(trainer_client_path(own))
      expect(own.reload).to have_attributes(name: "Nové Meno", email: "novy@example.com", role: "client",
        trainer_id: trainer.id, active: true)
    end

    it "shows the edit form prefilled and rejects invalid edits with 422" do
      get edit_trainer_client_path(own)
      expect(response.body).to include("eva@example.com", "Uložiť")

      patch trainer_client_path(own), params: client_params(email: "cudzi@example.com")
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Tento e-mail už existuje.")
      expect(own.reload.email).to eq("eva@example.com")
    end

    it "allows keeping the own email on edit" do
      patch trainer_client_path(own), params: client_params(email: "eva@example.com")

      expect(response).to redirect_to(trainer_client_path(own))
    end

    it "edits a completed client: new email logs in, old does not, password stays (SPEC 2.4)" do
      done = create(:completed_client, trainer: trainer, email: "stary@example.com")
      patch trainer_client_path(done), params: client_params(name: done.name, email: "novy@example.com")
      sign_out trainer

      post user_session_path, params: { user: { email: "stary@example.com", password: "Heslo-12345678" } }
      expect(response).to have_http_status(:unprocessable_content)
      post user_session_path, params: { user: { email: "novy@example.com", password: "Heslo-12345678" } }
      expect(response).to redirect_to(client_calendar_path)
    end

    describe "foreign client (SPEC 16.1)" do
      it "answers 404 for every read and write and changes nothing" do
        get trainer_client_path(foreign)
        expect(response).to have_http_status(:not_found)
        get edit_trainer_client_path(foreign)
        expect(response).to have_http_status(:not_found)
        patch trainer_client_path(foreign), params: client_params
        expect(response).to have_http_status(:not_found)
        post trainer_client_invitation_path(foreign)
        expect(response).to have_http_status(:not_found)
        patch trainer_client_activation_path(foreign), params: { active: "false" }
        expect(response).to have_http_status(:not_found)

        expect(foreign.reload).to have_attributes(name: "Cudzí Klient", email: "cudzi@example.com", active: true,
          invitation_token: nil)
        expect(ActionMailer::Base.deliveries).to be_empty
      end

      it "answers 404 for a trainer record and a nonexistent id" do
        get trainer_client_path(other_trainer)
        expect(response).to have_http_status(:not_found)
        get trainer_client_path(0)
        expect(response).to have_http_status(:not_found)
      end

      it "is not reachable through invited_by" do
        foreign.update_columns(invited_by_type: "User", invited_by_id: trainer.id)
        get trainer_client_path(foreign)

        expect(response).to have_http_status(:not_found)
      end
    end

    describe "invitation" do
      before { ActionMailer::Base.deliveries.clear }

      it "sends an invitation and shows its validity (SPEC 2.2)" do
        post trainer_client_invitation_path(own)

        expect(response).to redirect_to(trainer_client_path(own))
        expect(ActionMailer::Base.deliveries.size).to eq(1)
        expect(ActionMailer::Base.deliveries.last.to).to eq([ "eva@example.com" ])
        follow_redirect!
        expect(response.body).to include("Pozvánka odoslaná.", "Pozvánka odoslaná, platná do")
        expect(own.reload).not_to be_completed
      end

      it "rejects a second send while valid, and sends for an inactive client never" do
        post trainer_client_invitation_path(own)
        post trainer_client_invitation_path(own)
        expect(response).to have_http_status(:unprocessable_content)
        expect(response.body).to include("Platná pozvánka už bola odoslaná.")

        inactive = create(:incomplete_client, trainer: trainer, active: false)
        post trainer_client_invitation_path(inactive)
        expect(response).to have_http_status(:unprocessable_content)
        expect(response.body).to include("Pozvánku možno poslať iba aktívnemu klientovi.")
        expect(ActionMailer::Base.deliveries.size).to eq(1)
      end

      it "shows the delivery failure and keeps the previous state (7.10)" do
        with_failing_smtp { post trainer_client_invitation_path(own) }

        expect(response).to have_http_status(:unprocessable_content)
        expect(response.body).to include("Pozvánku sa nepodarilo odoslať. Skúste to znova neskôr.")
        expect(own.reload.invitation_state).to eq(:not_sent)
      end

      it "limits sending to 5 per hour per client and works again later (5.6)" do
        freeze_time do
          5.times do
            own.update_columns(invitation_token: nil, invitation_sent_at: nil)
            post trainer_client_invitation_path(own)
            expect(response).to have_http_status(:see_other)
          end
          own.update_columns(invitation_token: nil, invitation_sent_at: nil)
          post trainer_client_invitation_path(own)
          expect(response).to have_http_status(:too_many_requests)
          expect(response.body).to include("Príliš veľa pokusov. Skúste to znova o niekoľko minút.")

          other = create(:incomplete_client, trainer: trainer)
          post trainer_client_invitation_path(other)
          expect(response).to have_http_status(:see_other)

          travel 1.hour + 1.second
          own.update_columns(invitation_token: nil, invitation_sent_at: nil)
          post trainer_client_invitation_path(own)
          expect(response).to have_http_status(:see_other)
        end
      end

      it "does not let a foreign trainer's attempts use up the own trainer's limit (5.6)" do
        freeze_time do
          sign_out trainer
          sign_in other_trainer
          5.times do
            post trainer_client_invitation_path(own)
            expect(response).to have_http_status(:not_found)
          end

          sign_out other_trainer
          sign_in trainer
          5.times do
            own.update_columns(invitation_token: nil, invitation_sent_at: nil)
            post trainer_client_invitation_path(own)
            expect(response).to have_http_status(:see_other)
          end
          post trainer_client_invitation_path(own)
          expect(response).to have_http_status(:too_many_requests)
        end
      end
    end

    describe "activation" do
      let!(:done) { create(:completed_client, trainer: trainer, name: "Hotový Klient") }

      it "deactivates a client without future bookings and the client loses the session (SPEC 6A.1)" do
        patch trainer_client_activation_path(done), params: { active: "false" }

        expect(response).to redirect_to(trainer_client_path(done))
        expect(done.reload).not_to be_active
        follow_redirect!
        expect(response.body).to include("Klient bol deaktivovaný.", "Neaktívny", "Aktivovať")
      end

      it "ends the session of a deactivated client on the next request" do
        sign_out trainer
        client_session = open_session
        trainer_session = open_session
        client_session.post user_session_path, params: { user: { email: done.email, password: "Heslo-12345678" } }
        client_session.get client_calendar_path
        expect(client_session.response).to have_http_status(:ok)

        trainer_session.post user_session_path, params: { user: { email: trainer.email, password: "Heslo-12345678" } }
        trainer_session.patch trainer_client_activation_path(done), params: { active: "false" }
        expect(done.reload).not_to be_active

        client_session.get client_calendar_path
        expect(client_session.response).to have_http_status(:found)
        expect(client_session.response.location).to end_with(new_user_session_path)
        client_session.follow_redirect!
        expect(client_session.response.body).to include("Váš prístup bol deaktivovaný. Kontaktujte svojho trénera.")
      end

      it "blocks deactivation with future confirmed bookings, lists them and changes nothing" do
        booking = create(:booking, trainer: trainer, client: done, starts_at: Time.zone.local(2030, 1, 7, 10, 0).utc)
        travel_to(Time.zone.local(2029, 12, 1))

        patch trainer_client_activation_path(done), params: { active: "false" }

        expect(response).to have_http_status(:unprocessable_content)
        expect(response.body).to include("Klienta nemožno deaktivovať, má budúce potvrdené rezervácie.",
          "7. 1. 2030, 10:00–11:00, Hotový Klient")
        expect(done.reload).to be_active
        expect(booking.reload).to be_confirmed
      end

      it "allows deactivation with only past or cancelled bookings" do
        create(:booking, trainer: trainer, client: done, starts_at: Time.utc(2020, 1, 6, 9, 0))
        create(:cancelled_booking, trainer: trainer, client: done, starts_at: 3.days.from_now.beginning_of_hour)

        patch trainer_client_activation_path(done), params: { active: "false" }

        expect(done.reload).not_to be_active
      end

      it "reactivates a client; the client logs in again with the old password (SPEC 6A.2)" do
        deactivated = create(:deactivated_client, trainer: trainer)
        patch trainer_client_activation_path(deactivated), params: { active: "true" }

        expect(response).to redirect_to(trainer_client_path(deactivated))
        expect(deactivated.reload).to be_active
        sign_out trainer
        post user_session_path, params: { user: { email: deactivated.email, password: "Heslo-12345678" } }
        expect(response).to redirect_to(client_calendar_path)
      end

      it "does not make an incomplete client able to log in when reactivated" do
        incomplete = create(:incomplete_client, trainer: trainer, active: false)
        patch trainer_client_activation_path(incomplete), params: { active: "true" }

        expect(incomplete.reload).to be_active
        expect(incomplete).not_to be_can_log_in
      end

      it "rejects anything but 'true' and 'false' with 400" do
        [ "yes", "1", "", nil ].each do |value|
          patch trainer_client_activation_path(done), params: { active: value }
          expect(response).to have_http_status(:bad_request)
        end
        patch trainer_client_activation_path(done), params: { active: [ "false" ] }
        expect(response).to have_http_status(:bad_request)
        expect(done.reload).to be_active
      end
    end
  end
end
