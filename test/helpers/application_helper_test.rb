require "test_helper"

class ApplicationHelperTest < ActionView::TestCase
  test "format_money" do
    assert_equal "$3,299.00", format_money(329_900, "MXN")
    assert_equal "$0.50", format_money(50, nil)
    assert_equal "USD 12.00", format_money(1_200, "USD")
    assert_equal "—", format_money(nil, "MXN")
  end

  test "format_signed_change" do
    assert_equal "+$20.00", format_signed_change(2_000)
    assert_equal "-$20.00", format_signed_change(-2_000)
    assert_equal "$0.00", format_signed_change(0)
  end

  test "format_timestamp" do
    assert_equal "2026-11-25 09:00:00 UTC", format_timestamp(Time.utc(2026, 11, 25, 9))
    assert_equal "—", format_timestamp(nil)
  end
end
