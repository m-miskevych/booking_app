require "rails_helper"

RSpec.describe "Invitation email" do
  let(:trainer) { create(:trainer, name: "Tomáš Tréner") }
  let(:client) { create(:incomplete_client, trainer: trainer, name: "Eva Nováková", email: "eva@example.com") }
  let(:mail) do
    travel_to(Time.utc(2026, 12, 1, 9, 30)) do
      client.invite!(trainer)
    end
    ActionMailer::Base.deliveries.last
  end

  before { ActionMailer::Base.deliveries.clear }

  it "goes to the client with a Slovak subject and the configured sender" do
    expect(mail.to).to eq([ "eva@example.com" ])
    expect(mail.from).to eq([ Devise.mailer_sender ])
    expect(mail.subject).to eq("Pozvánka do aplikácie Rezervácie tréningov")
  end

  it "greets the client, names the trainer, has the button, the link and the validity (SPEC 2.2)" do
    token = mail.html_part.decoded[/invitation_token=([^"&\s]+)/, 1]

    [ mail.html_part.decoded, mail.text_part.decoded ].each do |body|
      expect(body).to include("Dobrý deň, Eva Nováková,")
      expect(body).to include("Tomáš Tréner")
      expect(body).to include("Vytvoriť účet")
      expect(body).to include("http://example.com/users/invitation/accept?invitation_token=#{token}")
      expect(body).to include("Odkaz je platný do 4. 12. 2026, 10:30.")
    end
  end

  it "is sent synchronously through the :test delivery method" do
    expect(ActionMailer::Base.delivery_method).to eq(:test)
    expect { client.invite!(trainer) }.to change(ActionMailer::Base.deliveries, :size).by(1)
  end
end
