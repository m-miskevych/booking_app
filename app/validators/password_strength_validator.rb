# Checks the password rules from DESIGN.md §5.2. All unmet rules are reported at
# once. A blank value is ignored: presence is the job of Devise :validatable.
class PasswordStrengthValidator < ActiveModel::EachValidator
  MIN_LENGTH = 12
  MAX_LENGTH = 128

  def validate_each(record, attribute, value)
    return if value.blank?

    if value.length < MIN_LENGTH
      record.errors.add(attribute, :too_short, count: MIN_LENGTH)
    end
    # Devise :validatable reports too_long for the same limit; avoid a duplicate.
    if value.length > MAX_LENGTH && !record.errors.added?(attribute, :too_long, count: MAX_LENGTH)
      record.errors.add(attribute, :too_long, count: MAX_LENGTH)
    end
    record.errors.add(attribute, :missing_uppercase) unless value.match?(/[[:upper:]]/)
    record.errors.add(attribute, :missing_digit) unless value.match?(/[[:digit:]]/)
    record.errors.add(attribute, :missing_special) unless value.match?(/[^[:alpha:][:digit:][:space:]]/)
  end
end
