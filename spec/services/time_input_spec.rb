require "rails_helper"

RSpec.describe TimeInput do
  describe ".parse" do
    it "interprets date and time in Europe/Bratislava and returns the UTC instant (SPEC Constraint 5)" do
      expect(described_class.parse(date: "2030-01-07", time: "09:30").utc).to eq(Time.utc(2030, 1, 7, 8, 30))
      expect(described_class.parse(date: "2030-07-08", time: "09:30").utc).to eq(Time.utc(2030, 7, 8, 7, 30))
    end

    it "rejects invalid dates and times with their keys" do
      [ "", "2030-1-7", "2030-02-30", "07.01.2030", nil, [ "2030-01-07" ] ].each do |date|
        expect { described_class.parse(date: date, time: "09:00") }.to raise_error(described_class::Error) { |e| expect(e.key).to eq(:invalid_date) }
      end
      [ "9:00", "24:00", "09:60", "09:00:00", "", nil, "ab:cd" ].each do |time|
        expect { described_class.parse(date: "2030-01-07", time: time) }.to raise_error(described_class::Error) { |e| expect(e.key).to eq(:invalid_time) }
      end
    end

    it "rejects a non-existent time in the spring gap and an ambiguous one in the autumn overlap" do
      expect { described_class.parse(date: "2030-03-31", time: "02:30") }.to raise_error(described_class::Error) { |e| expect(e.key).to eq(:nonexistent_time) }
      expect { described_class.parse(date: "2030-10-27", time: "02:30") }.to raise_error(described_class::Error) { |e| expect(e.key).to eq(:ambiguous_time) }
      expect(described_class.parse(date: "2030-03-31", time: "03:00").utc).to eq(Time.utc(2030, 3, 31, 1, 0))
      expect(described_class.parse(date: "2030-03-31", time: "01:30").utc).to eq(Time.utc(2030, 3, 31, 0, 30))
      expect(described_class.parse(date: "2030-10-27", time: "03:00").utc).to eq(Time.utc(2030, 10, 27, 2, 0))
    end
  end

  describe ".half_hour?" do
    it "accepts :00 and :30 only" do
      expect(described_class.half_hour?(Time.utc(2030, 1, 7, 8, 0))).to be(true)
      expect(described_class.half_hour?(Time.utc(2030, 1, 7, 8, 30))).to be(true)
      expect(described_class.half_hour?(Time.utc(2030, 1, 7, 8, 15))).to be(false)
      expect(described_class.half_hour?(Time.utc(2030, 1, 7, 8, 30, 1))).to be(false)
    end
  end

  describe ".unambiguous_local?" do
    it "is false for instants whose local time is ambiguous" do
      expect(described_class.unambiguous_local?(Time.utc(2030, 10, 27, 0, 30))).to be(false) # 02:30 CEST
      expect(described_class.unambiguous_local?(Time.utc(2030, 10, 27, 1, 30))).to be(false) # 02:30 CET
      expect(described_class.unambiguous_local?(Time.utc(2030, 10, 27, 2, 0))).to be(true)   # 03:00 CET
      expect(described_class.unambiguous_local?(Time.utc(2030, 3, 31, 1, 0))).to be(true)    # 03:00 CEST
    end
  end

  describe ".date_or_nil" do
    it "returns nil for invalid values" do
      expect(described_class.date_or_nil("2030-01-07")).to eq(Date.new(2030, 1, 7))
      expect(described_class.date_or_nil("nonsense")).to be_nil
      expect(described_class.date_or_nil(nil)).to be_nil
    end
  end
end
