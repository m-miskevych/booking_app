module ApplicationHelper
  # Calendar of the signed-in user's role (login destination, DESIGN.md 5.1).
  def role_calendar_path
    current_user.trainer? ? trainer_calendar_path : client_calendar_path
  end

  # Error messages of one attribute. The messages are complete Slovak sentences
  # shown next to the field, without the attribute name (DESIGN.md 5.2).
  def field_errors(record, attribute)
    record.errors[attribute]
  end

  # Slovak label of the derived invitation state (DESIGN.md 4.6).
  def invitation_state_label(client)
    state = client.invitation_state
    if state == :valid
      t("invitation_states.valid", until: l(client.invitation_expires_at, format: :local))
    else
      t("invitation_states.#{state}")
    end
  end
end
