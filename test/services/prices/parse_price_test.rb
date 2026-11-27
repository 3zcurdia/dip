require "test_helper"

class Prices::ParsePriceTest < ActiveSupport::TestCase
  test "parses MX peso text to cents" do
    assert_equal 123_456, Prices::ParsePrice.call(text: "$1,234.56")
    assert_equal 123_456, Prices::ParsePrice.call(text: "MX$1,234.56")
    assert_equal 50, Prices::ParsePrice.call(text: "$0.50")
  end

  test "returns nil for unparseable price text" do
    assert_nil Prices::ParsePrice.call(text: "12,34.5")
    assert_nil Prices::ParsePrice.call(text: "precio no disponible")
  end

  test "returns nil for blank price text" do
    assert_nil Prices::ParsePrice.call(text: nil)
    assert_nil Prices::ParsePrice.call(text: "")
    assert_nil Prices::ParsePrice.call(text: "   ")
  end
end
