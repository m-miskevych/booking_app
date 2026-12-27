# Return navigation (DESIGN.md 5.7, 6.6): `return_to` is accepted only as a relative
# path inside the actor's own area; anything else falls back to the role calendar.
module ReturnNavigation
  extend ActiveSupport::Concern

  private

  def safe_return_path(value)
    prefix = current_user.trainer? ? "/trainer/" : "/client/"
    return default_return_path unless value.is_a?(String) && value.start_with?(prefix)
    return default_return_path if value.match?(/[\\\u0000-\u001f\u007f]/) || value.split("?").first.split("/").include?("..")

    value
  end

  def default_return_path
    current_user.trainer? ? trainer_calendar_path : client_calendar_path
  end
end
