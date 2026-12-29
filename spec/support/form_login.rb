# Logs in through the login form and waits for the role's calendar.
#
# Use it for a second Capybara session in one system test instead of `sign_in`: the Warden
# test helper logs in whichever request comes next, so a request from the other browser
# (for example a Turbo prefetch) could take it and leave this session logged out.
module FormLogin
  def log_in_through_form(user, password: "Heslo-12345678")
    visit new_user_session_path
    expect(page).to have_current_path(new_user_session_path)
    fill_in "E-mail", with: user.email
    fill_in "Heslo", with: password
    click_button "Prihlásiť sa"
    home = user.trainer? ? trainer_calendar_path : client_calendar_path
    expect(page).to have_current_path(home, ignore_query: true)
  end
end

RSpec.configure { |config| config.include FormLogin, type: :system }
