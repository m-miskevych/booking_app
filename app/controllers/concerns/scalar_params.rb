# A scalar form input that arrives as a hash or array is a malformed request (400),
# never a 500 (DESIGN.md 6.1).
module ScalarParams
  extend ActiveSupport::Concern

  private

  def scalar_param(key)
    value = params[key]
    raise ActionController::BadRequest unless value.nil? || value.is_a?(String)

    value
  end
end
