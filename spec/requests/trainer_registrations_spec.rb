require "rails_helper"

RSpec.describe "Trainer registration", type: :request do
  let(:strong_password) { "Heslo-12345678" }

  def register(overrides = {})
    post trainers_path, params: { user: {
      name: "Jana Trénerová", email: "jana@example.com",
      password: strong_password, password_confirmation: strong_password
    }.merge(overrides) }
  end

  it "shows the registration form in Slovak with the password hints (SPEC 1.1)" do
    get new_trainer_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Vytvoriť účet")
    expect(response.body).to include("aspoň 12 znakov", "aspoň jedno veľké písmeno", "aspoň jednu číslicu", "aspoň jeden špeciálny znak")
  end

  it "creates a trainer without an invitation, logs in and opens the calendar (SPEC 1.1)" do
    expect { register }.to change(User, :count).by(1)

    user = User.find_by!(email: "jana@example.com")
    expect(user).to have_attributes(role: "trainer", trainer_id: nil, active: true, name: "Jana Trénerová")
    expect(user.invitation_token).to be_nil
    expect(user.invitation_sent_at).to be_nil
    expect(response).to redirect_to(trainer_calendar_path)
    expect(response).to have_http_status(:see_other)

    follow_redirect!
    expect(response).to have_http_status(:ok)
  end

  it "normalizes the email" do
    register(email: "  Jana@Example.COM ")
    expect(User.find_by(email: "jana@example.com")).to be_present
  end

  it "creates nothing and shows errors for missing fields (SPEC 1.1)" do
    expect { register(name: "", email: "", password: "", password_confirmation: "") }.not_to change(User, :count)

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("Meno je povinné.", "E-mail je povinný.", "Heslo je povinné.")
  end

  it "rejects an invalid email (SPEC 1.1)" do
    expect { register(email: "not-an-email") }.not_to change(User, :count)
    expect(response.body).to include("E-mail nie je platný.")
  end

  it "rejects an email already used by any user, in any letter case (SPEC 1.1)" do
    create(:incomplete_client, email: "jana@example.com")

    expect { register(email: "JANA@example.com") }.not_to change(User, :count)
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("Tento e-mail už existuje.")
  end

  it "rejects a weak password and keeps the name and email, never the password (SPEC 1.1)" do
    expect { register(password: "short", password_confirmation: "short") }.not_to change(User, :count)

    expect(response.body).to include("Jana Trénerová", "jana@example.com")
    expect(response.body).not_to include('value="short"')
  end

  it "rejects a mismatching confirmation" do
    expect { register(password_confirmation: "Heslo-99999999") }.not_to change(User, :count)
    expect(response.body).to include("Potvrdenie hesla sa nezhoduje s heslom.")
  end

  it "rejects a request without any confirmation field" do
    expect do
      post trainers_path, params: { user: { name: "A", email: "a@example.com", password: strong_password } }
    end.not_to change(User, :count)
  end

  describe "password rules (SPEC 17.1)" do
    def password_messages
      Nokogiri::HTML(response.body).css("ul.text-red-700 li").map(&:text)
    end

    it "rejects 11 characters with exactly one length message" do
      register(password: "Abcdefgh-12", password_confirmation: "Abcdefgh-12")

      expect(password_messages).to eq([ "Heslo musí mať aspoň 12 znakov." ])
    end

    it "accepts 12 and 128 characters" do
      register(password: "Abcdefghi-12", password_confirmation: "Abcdefghi-12")
      expect(response).to have_http_status(:see_other)

      delete destroy_user_session_path
      long = "A1-#{'a' * 125}"
      expect(long.length).to eq(128)
      register(email: "druhy@example.com", password: long, password_confirmation: long)
      expect(response).to have_http_status(:see_other)
    end

    it "rejects 129 characters with exactly one length message" do
      long = "A1-#{'a' * 126}"
      register(password: long, password_confirmation: long)

      expect(response).to have_http_status(:unprocessable_content)
      expect(password_messages).to eq([ "Heslo môže mať najviac 128 znakov." ])
    end

    {
      "uppercase" => [ "abcdefghi-12", "Heslo musí obsahovať aspoň jedno veľké písmeno." ],
      "digit" => [ "Abcdefghij-kl", "Heslo musí obsahovať aspoň jednu číslicu." ],
      "special" => [ "Abcdefghijk12", "Heslo musí obsahovať aspoň jeden špeciálny znak." ]
    }.each do |rule, (password, message)|
      it "rejects a password without #{rule}" do
        register(password: password, password_confirmation: password)

        expect(response).to have_http_status(:unprocessable_content)
        expect(password_messages).to eq([ message ])
      end
    end

    it "shows all unmet rules at once, without English attribute names" do
      register(password: "abc", password_confirmation: "abc")

      expect(password_messages).to eq([
        "Heslo musí mať aspoň 12 znakov.",
        "Heslo musí obsahovať aspoň jedno veľké písmeno.",
        "Heslo musí obsahovať aspoň jednu číslicu.",
        "Heslo musí obsahovať aspoň jeden špeciálny znak."
      ])
      expect(response.body).not_to match(/Password|Email |Name /)
    end
  end

  describe "forged input (DESIGN.md 5.5)" do
    it "ignores role, trainer_id and active: a request with role=client creates a trainer" do
      other = create(:trainer)
      register(role: "client", trainer_id: other.id, active: "false", invitation_accepted_at: 1.day.ago.to_s)

      user = User.find_by!(email: "jana@example.com")
      expect(user).to have_attributes(role: "trainer", trainer_id: nil, active: true, invitation_accepted_at: nil)
    end
  end

  it "redirects a logged-in user to their calendar" do
    sign_in create(:trainer)
    get new_trainer_path
    expect(response).to redirect_to(trainer_calendar_path)
  end

  describe "rate limit (DESIGN.md 5.6)" do
    it "allows 10 attempts per hour per IP, then returns 429 until the window passes" do
      10.times { register(email: "") }
      expect(response).to have_http_status(:unprocessable_content)

      register
      expect(response).to have_http_status(:too_many_requests)
      expect(response.body).to include("Príliš veľa pokusov. Skúste to znova o niekoľko minút.")
      expect(User.count).to eq(0)

      travel 61.minutes do
        register
        expect(response).to have_http_status(:see_other)
      end
    end
  end

  it "keeps CSRF protection enabled (DESIGN.md 5.7)" do
    original = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    expect { register }.not_to change(User, :count)
    expect(response).to have_http_status(:unprocessable_content)
  ensure
    ActionController::Base.allow_forgery_protection = original
  end
end
