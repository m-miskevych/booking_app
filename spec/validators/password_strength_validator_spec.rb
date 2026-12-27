require "rails_helper"

RSpec.describe PasswordStrengthValidator do
  let(:model) do
    Class.new do
      include ActiveModel::Model
      attr_accessor :password

      def self.name = "User"

      validates :password, password_strength: true
    end
  end

  def keys_for(password)
    record = model.new(password: password)
    record.valid?
    record.errors.details[:password].pluck(:error)
  end

  it "accepts a strong password" do
    expect(keys_for("Abcdefghij1!")).to be_empty
  end

  it "accepts exactly 12 and exactly 128 characters" do
    expect(keys_for("Aa1!" + "x" * 8)).to be_empty
    expect(keys_for("Aa1!" + "x" * 124)).to be_empty
  end

  it "rejects 11 characters" do
    expect(keys_for("Aa1!" + "x" * 7)).to eq([ :too_short ])
  end

  it "rejects 129 characters" do
    expect(keys_for("Aa1!" + "x" * 125)).to eq([ :too_long ])
  end

  it "rejects a missing uppercase letter" do
    expect(keys_for("abcdefghij1!")).to eq([ :missing_uppercase ])
  end

  it "rejects a missing digit" do
    expect(keys_for("Abcdefghijk!")).to eq([ :missing_digit ])
  end

  it "rejects a missing special character; whitespace is not special" do
    expect(keys_for("Abcdefghijk1")).to eq([ :missing_special ])
    expect(keys_for("Abcdefgh ijk1")).to eq([ :missing_special ])
  end

  it "accepts non-ASCII uppercase and special characters" do
    expect(keys_for("Éabcdefghij1§")).to be_empty
  end

  it "reports all unmet rules at once" do
    expect(keys_for("abc")).to contain_exactly(:too_short, :missing_uppercase, :missing_digit, :missing_special)
  end

  it "ignores a blank password" do
    expect(keys_for(nil)).to be_empty
  end
end
