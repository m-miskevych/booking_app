require "rails_helper"

RSpec.describe "Application configuration" do
  it "uses Europe/Bratislava and the Slovak locale only" do
    expect(Rails.application.config.time_zone).to eq("Europe/Bratislava")
    expect(I18n.default_locale).to eq(:sk)
    expect(I18n.available_locales).to eq([ :sk ])
  end

  it "has btree_gist enabled" do
    expect(ActiveRecord::Base.connection.extension_enabled?("btree_gist")).to be(true)
  end
end
