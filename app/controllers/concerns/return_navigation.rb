# Return navigation (DESIGN.md 5.7, 6.6): `return_to` is accepted only as a relative
# path inside the actor's own area; anything else falls back to the role calendar.
module ReturnNavigation
  extend ActiveSupport::Concern

  private

  def safe_return_path(value)
    prefix = current_user.trainer? ? "/trainer/" : "/client/"
    return default_return_path unless value.is_a?(String) && value.start_with?(prefix)
    return default_return_path if value.match?(/[\\\u0000-\u001f\u007f]/) || dot_segments?(value)

    value
  end

  # Path segments of "." or ".." are rejected also when percent-encoded (`%2e%2e`),
  # and when the encoding hides a backslash or a control character.
  def dot_segments?(value)
    decoded = CGI.unescape(value.split(/[?#]/).first.to_s.gsub("+", "%2B"))
    return true if decoded.match?(/[\\\u0000-\u001f\u007f]/)

    decoded.split("/").any? { |segment| [ ".", ".." ].include?(segment) }
  end

  def default_return_path
    current_user.trainer? ? trainer_calendar_path : client_calendar_path
  end
end
