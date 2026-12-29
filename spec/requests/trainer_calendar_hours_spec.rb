require "rails_helper"

# Hour axis of the trainer calendar (DESIGN.md 6.5, 7.8): 6:00–22:00 by default, widened to
# whole hours so every availability range and booking on the displayed days is fully visible.
RSpec.describe "Trainer calendar hour axis", type: :request do
  let(:trainer) { create(:trainer) }
  let(:client) { create(:completed_client, trainer: trainer, name: "Anna Nováková") }
  let(:monday) { "2030-01-07" }

  before { sign_in trainer }

  def show(date, view)
    get trainer_calendar_path(date: date, view: view)
    expect(response).to have_http_status(:ok)
    Nokogiri::HTML(response.body)
  end

  def axis(html) = html.at_css("[data-hours]")["data-hours"]
  def axis_labels(html) = html.css("[data-hours] span").map(&:text)
  def column(html, date) = html.at_css("[data-date='#{date}'] > div.relative")
  def blocks(html, date, kind) = column(html, date).css("[data-kind='#{kind}']").map { |node| node["style"] }

  it "shows 6:00 to 22:00 by default, 3rem per hour, with the axis, lines and blocks on the same scale" do
    booking_for(trainer, monday, "10:00", client: client, created_by: trainer)
    html = show(monday, "day")

    expect(axis(html)).to eq("6-22")
    expect(axis_labels(html)).to eq((6..21).map { |hour| format("%02d:00", hour) })
    expect(html.at_css("[data-hours]")["style"]).to eq("height: 48rem;")
    expect(column(html, monday)["style"]).to eq("height: 48rem;")
    expect(column(html, monday).css(".border-t").size).to eq(16)
    expect(column(html, monday).css(".border-t").map { |line| line["style"] }).to include("top: 25.0%;")
    # 10:00 is 4 h after 6:00 on a 16 h axis.
    expect(blocks(html, monday, "booking")).to eq([ "top: 25.0%; height: 6.25%;" ])
  end

  it "widens the axis to an earlier whole hour for availability starting at 5:00" do
    range_for(trainer, monday, "05:00", "07:00")
    html = show(monday, "day")

    expect(axis(html)).to eq("5-22")
    expect(axis_labels(html).first).to eq("05:00")
    expect(column(html, monday)["style"]).to eq("height: 51rem;")
    expect(blocks(html, monday, "availability")).to eq([ "top: 0.0%; height: 11.765%;" ])
  end

  it "widens the axis to a later whole hour for availability ending at 23:00" do
    range_for(trainer, monday, "21:00", "23:00")
    html = show(monday, "day")

    expect(axis(html)).to eq("6-23")
    expect(axis_labels(html).last).to eq("22:00")
    expect(column(html, monday)["style"]).to eq("height: 51rem;")
    expect(blocks(html, monday, "availability")).to eq([ "top: 88.235%; height: 11.765%;" ])
  end

  it "rounds a half hour outside the default range to the nearest whole hour" do
    range_for(trainer, monday, "05:30", "07:00")
    range_for(trainer, monday, "21:00", "22:30")

    expect(axis(show(monday, "day"))).to eq("5-23")
  end

  it "ignores entries on days that are not displayed" do
    range_for(trainer, "2030-01-08", "04:00", "06:00")

    expect(axis(show(monday, "day"))).to eq("6-22")
  end

  describe "a session from 23:30 to 00:30" do
    let(:tuesday) { "2030-01-08" }
    let(:wednesday) { "2030-01-09" }

    before { booking_for(trainer, tuesday, "23:30", client: client, created_by: trainer) }

    it "extends the first day's axis to midnight and draws the block at its end" do
      html = show(tuesday, "day")

      expect(axis(html)).to eq("6-24")
      expect(axis_labels(html).last).to eq("23:00")
      expect(blocks(html, tuesday, "booking")).to eq([ "top: 97.222%; height: 2.778%;" ])
    end

    it "extends the next day's axis from midnight and draws the block at its start" do
      html = show(wednesday, "day")

      expect(axis(html)).to eq("0-22")
      expect(axis_labels(html).first).to eq("00:00")
      expect(blocks(html, wednesday, "booking")).to eq([ "top: 0.0%; height: 2.273%;" ])
    end

    it "shows both parts in the week view on one shared full-day axis" do
      html = show(tuesday, "week")

      expect(axis(html)).to eq("0-24")
      expect(blocks(html, tuesday, "booking")).to eq([ "top: 97.917%; height: 2.083%;" ])
      expect(blocks(html, wednesday, "booking")).to eq([ "top: 0.0%; height: 2.083%;" ])
    end
  end

  it "gives every day of the week the same axis, widened by entries on different days" do
    range_for(trainer, monday, "05:00", "08:00")
    booking_for(trainer, "2030-01-11", "22:00", client: client, created_by: trainer)
    html = show(monday, "week")

    expect(axis(html)).to eq("5-23")
    days = (7..13).map { |day| format("2030-01-%02d", day) }
    expect(days.map { |day| column(html, day)["style"] }).to all(eq("height: 54rem;"))
    expect(blocks(html, monday, "availability")).to eq([ "top: 0.0%; height: 16.667%;" ])
    # 22:00–23:00 on Friday is the last of 18 hours.
    expect(blocks(html, "2030-01-11", "booking")).to eq([ "top: 94.444%; height: 5.556%;" ])
  end
end
