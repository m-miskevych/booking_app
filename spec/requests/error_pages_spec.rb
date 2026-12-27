require "rails_helper"

RSpec.describe "Error pages and malformed input", type: :request do
  describe "static pages in public/" do
    %w[400 404 406 422 500 406-unsupported-browser].each do |name|
      it "#{name}.html is a self-contained Slovak page" do
        html = Rails.public_path.join("#{name}.html").read
        expect(html).to include('lang="sk"', "<style>", "Späť na úvod")
        expect(html).not_to match(/<link|<script|https?:\/\//)
      end
    end
  end

  describe "status codes through real requests" do
    it "returns 404 with the Slovak page for an unknown URL" do
      get "/neexistuje"
      expect(response).to have_http_status(:not_found)
      expect(response.body).to include("Stránka sa nenašla")
    end

    it "returns 404 for an unknown URL requested as JSON" do
      get "/neexistuje", headers: { "Accept" => "application/json" }
      expect(response).to have_http_status(:not_found)
      get "/neexistuje.json"
      expect(response).to have_http_status(:not_found)
    end

    it "returns 400 with the Slovak page for invalid encoding" do
      get "/users/sign_in?x=%ff%fe"
      expect(response).to have_http_status(:bad_request)
      expect(response.body).to include("Neplatná požiadavka")
    end

    it "returns 406 for an unsupported format" do
      get "/users/sign_in.xml"
      expect(response).to have_http_status(:not_acceptable)
    end

    it "returns 422 with the Slovak page for a CSRF failure" do
      original = ActionController::Base.allow_forgery_protection
      ActionController::Base.allow_forgery_protection = true
      begin
        post "/users/sign_in", params: { user: { email: "a@b.sk", password: "x" } }
      ensure
        ActionController::Base.allow_forgery_protection = original
      end
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Požiadavku sa nepodarilo spracovať")
    end
  end

  describe "malformed parameters (user=foo)" do
    it "does not fail on login" do
      post "/users/sign_in", params: { user: "foo" }
      expect(response).to have_http_status(:bad_request)
    end

    it "does not fail on registration" do
      post "/trainers", params: { user: "foo" }
      expect(response).to have_http_status(:bad_request)
    end

    it "does not fail on recovery request" do
      post "/users/password", params: { user: "foo" }
      expect(response).to have_http_status(:bad_request)
    end

    it "does not fail on password reset" do
      put "/users/password", params: { user: "foo" }
      expect(response).to have_http_status(:bad_request)
    end
  end
end
