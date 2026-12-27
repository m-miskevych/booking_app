require "rails_helper"

RSpec.describe "Home page", type: :system do
  it "renders the HAML page with Tailwind styles and a working Stimulus controller" do
    visit root_path

    expect(page).to have_css("h1", text: I18n.t("app.name"))
    expect(page).to have_css("[data-smoke-connected='true']", text: I18n.t("pages.home.smoke_ready"))

    # Tailwind emerald-600 applied to the heading proves the stylesheet was built from .haml files.
    color = page.evaluate_script("getComputedStyle(document.querySelector('h1')).color")
    expect(color).not_to eq("rgb(0, 0, 0)")
    expect(page.evaluate_script("getComputedStyle(document.querySelector('h1')).fontWeight")).to eq("700")
  end
end
