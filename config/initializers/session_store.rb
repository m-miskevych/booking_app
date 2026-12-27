# Cookie session without "remember me" (DESIGN.md 5.1).
Rails.application.config.session_store :cookie_store,
  key: "_booking_app_session",
  httponly: true,
  same_site: :lax,
  secure: Rails.env.production?
