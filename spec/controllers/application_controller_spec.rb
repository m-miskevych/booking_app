require "rails_helper"

RSpec.describe ApplicationController, type: :controller do
  render_views

  controller do
    def index
      skip_authorization
      raise ActiveRecord::RecordNotFound
    end

    def show
      raise Pundit::NotAuthorizedError
    end

    def new
      head :ok # no authorize call
    end

    def edit
      authorize :trainer_area, :access?
      head :ok
    end
  end

  before do
    routes.draw do
      get "index" => "anonymous#index"
      get "show" => "anonymous#show"
      get "new" => "anonymous#new"
      get "edit" => "anonymous#edit"
    end
  end

  it "answers 404 in Slovak when a record is not found" do
    get :index

    expect(response).to have_http_status(:not_found)
    expect(response.body).to include("Stránka sa nenašla")
  end

  it "answers 403 in Slovak when a policy denies the action" do
    get :show

    expect(response).to have_http_status(:forbidden)
    expect(response.body).to include("Nemáte prístup")
  end

  it "fails an action that never authorizes (verify_authorized)" do
    expect { get :new }.to raise_error(Pundit::AuthorizationNotPerformedError)
  end

  it "passes an action that authorizes" do
    sign_in create(:trainer)
    get :edit
    expect(response).to have_http_status(:ok)
  end

  it "requires policy_scope in index actions (verify_policy_scoped)" do
    controller.singleton_class.send(:define_method, :index) { authorize(:trainer_area, :access?) && head(:ok) }
    sign_in create(:trainer)

    expect { get :index }.to raise_error(Pundit::PolicyScopingNotPerformedError)
  end
end
