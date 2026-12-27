module Users
  # Login and logout. Eligibility (active, completed) is enforced by
  # User#active_for_authentication? on every request (DESIGN.md 5.1).
  class SessionsController < Devise::SessionsController
    require_hash_params :user, only: :create

    rate_limit to: 10, within: 3.minutes, only: :create, name: "sign_in_ip",
      store: RateLimits::STORE, with: -> { render_too_many_requests }
    rate_limit to: 5, within: 3.minutes, only: :create, name: "sign_in_email",
      by: -> { submitted_email(:user, :email) || "no-email:#{request.remote_ip}" },
      store: RateLimits::STORE, with: -> { render_too_many_requests }
  end
end
