require "rails_helper"

RSpec.describe "Password reset email" do
  let(:user) { create(:completed_client, name: "Eva Nováková", email: "eva@example.com") }
  let(:mail) { Devise::Mailer.reset_password_instructions(user, "token-123") }

  it "goes to the account email with a Slovak subject and the configured sender" do
    expect(mail.to).to eq([ "eva@example.com" ])
    expect(mail.from).to eq([ Devise.mailer_sender ])
    expect(mail.subject).to eq("Obnovenie hesla")
  end

  it "contains the greeting, the button, the 15 minute validity and the link" do
    html = mail.html_part.decoded
    text = mail.text_part.decoded

    [ html, text ].each do |body|
      expect(body).to include("Dobrý deň, Eva Nováková,")
      expect(body).to include("Nastaviť nové heslo")
      expect(body).to include("Odkaz je platný 15 minút.")
      expect(body).to include("/users/password/edit?reset_password_token=token-123")
    end
  end

  it "builds the link from the configured host" do
    expect(mail.html_part.decoded).to include(
      Rails.application.routes.url_helpers.edit_user_password_url(reset_password_token: "token-123", host: "example.com")
    )
  end

  it "is sent synchronously through the :test delivery method" do
    expect(ActionMailer::Base.delivery_method).to eq(:test)
    expect { user.send_reset_password_instructions }.to change(ActionMailer::Base.deliveries, :size).by(1)
  end
end
