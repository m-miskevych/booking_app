require "rails_helper"

RSpec.describe "Health check", type: :request do
  it "returns 200 on /up" do
    get rails_health_check_path
    expect(response).to have_http_status(:ok)
  end

  it "serves the home page in Slovak" do
    get root_path
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Rezervácie tréningov")
  end
end
