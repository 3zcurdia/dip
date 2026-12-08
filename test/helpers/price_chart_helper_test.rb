require "test_helper"

class PriceChartHelperTest < ActionView::TestCase
  # format_money / format_timestamp are view helpers; include them
  # explicitly in case this test case only wires the helper under test.
  include ApplicationHelper

  Reading = Struct.new(:price_cents, :currency, :observed_at)

  def series
    [
      Reading.new(349_900, "MXN", Time.utc(2026, 11, 25, 9)),
      Reading.new(329_900, "MXN", Time.utc(2026, 11, 25, 10))
    ]
  end

  test "returns nil without observations" do
    assert_nil price_chart(observations: [])
  end

  test "spans the plot from the first to the last observation" do
    chart = price_chart(observations: series)

    assert_in_delta chart[:plot_left], chart[:points].first[:x], 0.001
    assert_in_delta chart[:plot_right], chart[:points].last[:x], 0.001
    # The higher price sits higher on the chart (smaller y).
    assert_operator chart[:points].first[:y], :<, chart[:points].last[:y]
    assert chart[:points].all? { |point| point[:y].between?(chart[:plot_top], chart[:plot_bottom]) }
    assert_nil chart[:target]

    assert_equal series.size, chart[:polyline].split.size
    assert chart[:y_ticks].any? { |tick| tick[:label] == "$3,400.00" }
    assert chart[:x_ticks].all? { |tick| tick[:label].match?(/\A\d{2} \w{3} \d{2}:\d{2} UTC\z/) }
    # Every tick also ships the instant and the local shape the frontend writes.
    assert_equal %w[short short short short], chart[:x_ticks].map { |tick| tick[:format] }
    assert_equal %w[2026-11-25T09:00:00Z 2026-11-25T09:20:00Z 2026-11-25T09:40:00Z 2026-11-25T10:00:00Z],
      chart[:x_ticks].map { |tick| tick[:utc] }
    assert_equal 4, chart[:x_ticks].size
    assert_equal "start", chart[:x_ticks].first[:anchor]
    assert_equal "end", chart[:x_ticks].last[:anchor]
  end

  test "carries the UTC instant and the price prefix on every reading's tooltip" do
    chart = price_chart(observations: series)

    assert_equal [ "2026-11-25T09:00:00Z", "2026-11-25T10:00:00Z" ], chart[:points].map { |point| point[:utc] }
    assert_equal [ "$3,499.00", "$3,299.00" ], chart[:points].map { |point| point[:prefix] }
    assert_equal [ "$3,499.00 — 2026-11-25 09:00:00 UTC", "$3,299.00 — 2026-11-25 10:00:00 UTC" ],
      chart[:points].map { |point| point[:title] }
  end

  test "summarizes the series in the aria label" do
    chart = price_chart(observations: series)

    assert_equal "Price over time from $3,499.00 at 2026-11-25 09:00:00 UTC to $3,299.00 at 2026-11-25 10:00:00 UTC.",
      chart[:aria_label]
  end

  test "keeps the target line inside the plot domain" do
    chart = price_chart(observations: series, target_cents: 300_000)

    refute_nil chart[:target]
    assert_equal "Target $3,000.00", chart[:target][:label]
    assert chart[:target][:y].between?(chart[:plot_top], chart[:plot_bottom])
    assert_match(/Target price \$3,000\.00\./, chart[:aria_label])
    # Both readings are above the target, so neither is a hit.
    assert chart[:points].none? { |point| point[:hit] }
  end

  test "marks readings at or below the target as hits" do
    readings = series + [ Reading.new(280_000, "MXN", Time.utc(2026, 11, 25, 11)) ]
    chart = price_chart(observations: readings, target_cents: 300_000)

    assert_equal [ false, false, true ], chart[:points].map { |point| point[:hit] }
    assert chart[:points].all? { |point| point[:y].between?(chart[:plot_top], chart[:plot_bottom]) }
  end

  test "centers a single reading with one time tick" do
    chart = price_chart(observations: series.last(1))

    assert_equal 1, chart[:points].size
    assert_in_delta (chart[:plot_left] + chart[:plot_right]) / 2.0, chart[:points].first[:x], 0.001
    assert_equal 1, chart[:x_ticks].size
    assert_equal "short-seconds", chart[:x_ticks].first[:format]
    assert_equal "2026-11-25T10:00:00Z", chart[:x_ticks].first[:utc]
    assert_equal "Single price reading of $3,299.00 at 2026-11-25 10:00:00 UTC.", chart[:aria_label]
    # A flat domain still gets a padded band and readable money ticks.
    assert chart[:points].first[:y].between?(chart[:plot_top], chart[:plot_bottom])
    assert chart[:y_ticks].any? { |tick| tick[:label].match?(/\$\d/) }
  end

  test "spreads identical timestamps evenly across the plot" do
    at = Time.utc(2026, 11, 25, 10)
    readings = [ Reading.new(349_900, "MXN", at), Reading.new(329_900, "MXN", at) ]
    chart = price_chart(observations: readings)

    assert_in_delta chart[:plot_left], chart[:points].first[:x], 0.001
    assert_in_delta chart[:plot_right], chart[:points].last[:x], 0.001
    assert_equal 1, chart[:x_ticks].size
  end

  test "labels ticks with seconds when the span is under five minutes" do
    readings = [
      Reading.new(349_900, "MXN", Time.utc(2026, 11, 25, 9, 0, 0)),
      Reading.new(329_900, "MXN", Time.utc(2026, 11, 25, 9, 0, 30))
    ]
    chart = price_chart(observations: readings)

    assert chart[:x_ticks].all? { |tick| tick[:label].match?(/\d{2}:\d{2}:\d{2} UTC\z/) }
    assert chart[:x_ticks].all? { |tick| tick[:format] == "short-seconds" }
    assert_equal 4, chart[:x_ticks].map { |tick| tick[:label] }.uniq.size
  end

  test "labels the axis in the requested currency" do
    chart = price_chart(observations: [ Reading.new(1_200, "USD", Time.utc(2026, 11, 25, 10)) ])

    assert chart[:y_ticks].any? { |tick| tick[:label].start_with?("USD ") }
  end
end
