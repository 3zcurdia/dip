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

  test "local_time_tag carries the UTC instant for the frontend local_time controller" do
    tag = local_time_tag(Time.utc(2026, 11, 25, 9))
    node = Nokogiri::HTML.fragment(tag).at_css("time")

    assert_equal "2026-11-25T09:00:00Z", node["datetime"]
    assert_equal "local-time", node["data-controller"]
    assert_equal "datetime", node["data-local-time-format-value"]
    # Without JavaScript the page still reads the unambiguous UTC string.
    assert_equal "2026-11-25 09:00:00 UTC", node.text
    assert_nil node["data-local-time-prefix-value"]
  end

  test "local_time_tag takes a local format and a prefix for chart tooltips" do
    node = Nokogiri::HTML.fragment(
      local_time_tag(Time.utc(2026, 11, 25, 9), format: "short-seconds", prefix: "$3,499.00")
    ).at_css("time")

    assert_equal "short-seconds", node["data-local-time-format-value"]
    assert_equal "$3,499.00", node["data-local-time-prefix-value"]
    assert_equal "$3,499.00 — 2026-11-25 09:00:00 UTC", node.text
  end

  test "local_time_tag renders a dash with no element when the time is missing" do
    assert_equal "—", local_time_tag(nil)
  end
end
