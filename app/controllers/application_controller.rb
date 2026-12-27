class ApplicationController < ActionController::Base
  include Pundit::Authorization

  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  # Changes to the importmap will invalidate the etag for HTML responses
  stale_when_importmap_changes

  # Every action authorizes (Pundit); Devise's own screens are public (DESIGN.md 5.5).
  after_action :verify_authorized, unless: :skip_pundit_verification?
  after_action :verify_policy_scoped, if: :verify_policy_scope?

  rescue_from Pundit::NotAuthorizedError, with: :render_forbidden
  rescue_from ActiveRecord::RecordNotFound, with: :render_not_found
  rescue_from ActionController::BadRequest, ActionController::ParameterMissing, with: :render_bad_request

  # Malformed parameters never cause a 500 (DESIGN.md 6.1): declare the top-level
  # keys that must be a hash (`user[email]=...`, not `user=foo`). Declare it
  # before any `rate_limit`, whose `by:` keys read the params.
  def self.require_hash_params(*keys, **options)
    before_action(**options) do
      keys.each do |key|
        raise ActionController::BadRequest unless params[key].nil? || params[key].is_a?(ActionController::Parameters)
      end
    end
  end

  private

  def skip_pundit_verification?
    devise_controller?
  end

  # Index-like actions must load records through policy_scope (404 by default for foreign records).
  def verify_policy_scope?
    action_name == "index" && !skip_pundit_verification?
  end

  # The role calendar is the default destination (DESIGN.md 5.1).
  def role_home_path(user)
    user.trainer? ? trainer_calendar_path : client_calendar_path
  end

  def after_sign_in_path_for(resource)
    role_home_path(resource)
  end

  def after_sign_out_path_for(_resource_or_scope)
    new_user_session_path
  end

  def render_forbidden
    render "errors/forbidden", status: :forbidden
  end

  def render_not_found
    render "errors/not_found", status: :not_found
  end

  def render_bad_request
    render file: Rails.public_path.join("400.html"), status: :bad_request, layout: false, formats: :html
  end

  # Used as `with:` of `rate_limit` (DESIGN.md 5.6).
  def render_too_many_requests
    render "errors/too_many_requests", status: :too_many_requests
  end

  # Normalized email of a submitted form, used as a rate limit key.
  def submitted_email(*path)
    params.dig(*path).to_s.strip.downcase.presence
  end
end
