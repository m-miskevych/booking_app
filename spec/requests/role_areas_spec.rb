require "rails_helper"

# Access part of SPEC 16.1 and 7.2/7.3 (DESIGN.md 5.5, D11): the role areas.
RSpec.describe "Role areas", type: :request do
  let(:trainer) { create(:trainer) }
  let(:client) { create(:completed_client, trainer: trainer) }

  it "redirects a visitor who is not logged in to the login page" do
    get trainer_calendar_path
    expect(response).to redirect_to(new_user_session_path)
    get client_calendar_path
    expect(response).to redirect_to(new_user_session_path)
  end

  it "lets a trainer open the trainer calendar" do
    sign_in trainer
    get trainer_calendar_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Kalendár", trainer.name, "Odhlásiť sa")
  end

  it "lets a client open the client calendar" do
    sign_in client
    get client_calendar_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Kalendár", client.name, "Odhlásiť sa")
  end

  it "answers 403 in Slovak for a client in the trainer area" do
    sign_in client
    get trainer_calendar_path

    expect(response).to have_http_status(:forbidden)
    expect(response.body).to include("Na túto stránku nemáte oprávnenie.")
  end

  it "answers 403 for a trainer in the client area" do
    sign_in trainer
    get client_calendar_path

    expect(response).to have_http_status(:forbidden)
  end

  it "does not let a client of one trainer into the area of another trainer either" do
    other_trainer = create(:trainer)
    create(:completed_client, trainer: other_trainer)
    sign_in client

    get trainer_calendar_path
    expect(response).to have_http_status(:forbidden)
  end

  it "answers 404 in Slovak for an unknown page" do
    sign_in trainer
    get "/trainer/neexistuje"

    expect(response).to have_http_status(:not_found)
    expect(response.body).to include("Stránka sa nenašla", "Požadovaná stránka neexistuje.")
    expect(response.body).not_to include("The page you were looking for")
  end

  it "answers 404 in Slovak for an unknown page of a visitor" do
    get "/neexistuje"

    expect(response).to have_http_status(:not_found)
    expect(response.body).to include("Stránka sa nenašla")
  end

  describe "with CSRF protection enabled" do
    around do |example|
      original = ActionController::Base.allow_forgery_protection
      ActionController::Base.allow_forgery_protection = true
      example.run
    ensure
      ActionController::Base.allow_forgery_protection = original
    end

    it "rejects a form without a valid token with a Slovak 422 page" do
      post user_session_path, params: { user: { email: trainer.email, password: "x" } }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Požiadavku sa nepodarilo spracovať", "Skúste to prosím znova.")
      expect(response.body).not_to include("The change you wanted was rejected")
    end
  end

  it "shows no navigation to a visitor and the user menu with logout to a logged-in user" do
    get new_user_session_path
    expect(response.body).not_to include("Odhlásiť sa")

    sign_in trainer
    get trainer_calendar_path
    expect(response.body).to include(%(action="#{destroy_user_session_path}"))
  end

  it "has no Devise Invitable or registration routes that are not planned (DESIGN.md 5.3, 6.2)" do
    paths = Rails.application.routes.routes.map { |r| "#{r.verb} #{r.path.spec}" }

    # Step 4 adds exactly the two acceptance routes and the trainer's "send invitation" route.
    expect(paths.grep(/invitation/).map { |p| p.sub("(.:format)", "") }).to contain_exactly(
      "GET /users/invitation/accept", "PUT /users/invitation", "POST /trainer/clients/:client_id/invitation"
    )
    expect(paths.grep(%r{users/sign_up|users/edit|users/cancel})).to be_empty
    expect(paths).to include(a_string_matching(%r{POST /trainers}))
  end
end
