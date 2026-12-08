module PriceChartHelper
  # Chart geometry in viewBox units. The SVG scales to its container's
  # width (width="100%" + viewBox), so these coordinates stay fixed.
  WIDTH = 720
  HEIGHT = 300
  PAD_LEFT = 96   # room for money labels such as "USD 3,299.00"
  PAD_RIGHT = 16
  PAD_TOP = 16
  PAD_BOTTOM = 44 # room for the time labels under the x axis

  # Contract: geometry for the price-over-time chart of `observations`,
  # which must be in chronological order (PriceObservation.chronological).
  # The y domain spans every price_cents plus `target_cents` (so the
  # target line is always on the chart) with 8% padding, or 5% of the value
  # when the domain is flat. The x axis spans observed_at, falling back to
  # even spacing when the span is zero (one observation, or identical
  # timestamps). `target_cents` nil draws no target line. Returns nil when
  # there are no observations, otherwise a hash with:
  #   :width, :height, :plot_left/right/top/bottom — canvas and plot box
  #   :y_ticks / :x_ticks — [{ y:, x:, label:, anchor: }] tick positions;
  #             every tick also carries :utc (ISO 8601) and :format (short |
  #             short-seconds) so the local_time controller can re-render it
  #             in the viewer's timezone
  #   :polyline — points string for the price line
  #   :points — [{ x:, y:, title:, utc:, prefix:, hit: }] one entry per
  #             observation; title is the UTC fallback text, utc the instant
  #             and prefix the price the tooltip puts in front of it; hit is
  #             true when the price is at or below the target
  #   :target — { y:, label: } of the target line, or nil
  #   :aria_label — one-sentence text summary of the series
  # Raises nothing.
  def price_chart(observations:, target_cents: nil, currency: nil, target_currency: "MXN")
    observations = observations.to_a
    return nil if observations.empty?

    currency = currency.presence || observations.last.currency.presence || "MXN"
    box = { left: PAD_LEFT, right: WIDTH - PAD_RIGHT, top: PAD_TOP, bottom: HEIGHT - PAD_BOTTOM,
            width: WIDTH - PAD_LEFT - PAD_RIGHT, height: HEIGHT - PAD_TOP - PAD_BOTTOM }
    low, high = y_domain(observations, target_cents)
    y_of = ->(value) { box[:top] + ((high - value) / (high - low).to_f) * box[:height] }
    x_of = x_positions(observations, box)

    points = observations.each_with_index.map do |observation, index|
      money = format_money(observation.price_cents, observation.currency)
      { x: x_of[index].round(1),
        y: y_of.call(observation.price_cents).round(1),
        title: "#{money} — #{format_timestamp(observation.observed_at)}",
        utc: observation.observed_at.utc.iso8601,
        prefix: money,
        hit: target_cents.present? && observation.price_cents <= target_cents }
    end

    { width: WIDTH,
      height: HEIGHT,
      plot_left: box[:left],
      plot_right: box[:right],
      plot_top: box[:top],
      plot_bottom: box[:bottom],
      y_ticks: y_axis_ticks(low, high, y_of).map { |value, y| { y: y.round(1), label: format_money(value, currency) } },
      x_ticks: x_axis_ticks(observations, box),
      polyline: points.map { |point| "#{point[:x]},#{point[:y]}" }.join(" "),
      points: points,
      target: target_cents.present? ? { y: y_of.call(target_cents).round(1), label: "Target #{format_money(target_cents, target_currency)}" } : nil,
      aria_label: chart_summary(observations, target_cents, currency, target_currency) }
  end

  private

  # Contract: the padded [low, high] y-domain covering every price and the
  # target. Raises nothing.
  def y_domain(observations, target_cents)
    prices = observations.map(&:price_cents)
    domain_min = [ prices.min, target_cents ].compact.min
    domain_max = [ prices.max, target_cents ].compact.max
    range = domain_max - domain_min
    pad = range.zero? ? [ (domain_max * 0.05).ceil, 1 ].max : (range * 0.08).ceil

    [ domain_min - pad, domain_max + pad ]
  end

  # Contract: one x pixel per observation — linear in observed_at when the
  # span is positive, evenly spaced across the plot otherwise (one
  # observation sits in the center). Raises nothing.
  def x_positions(observations, box)
    first = observations.first.observed_at
    span = observations.last.observed_at - first

    if span.positive?
      observations.map { |observation| box[:left] + ((observation.observed_at - first) / span.to_f) * box[:width] }
    elsif observations.size == 1
      [ box[:left] + box[:width] / 2.0 ]
    else
      Array.new(observations.size) { |index| box[:left] + index * (box[:width] / (observations.size - 1.0)) }
    end
  end

  # Contract: up to four time labels evenly spread over the span (anchored
  # start/middle/end so they cannot overflow the plot), or one centered
  # label when the span is zero. Labels carry seconds while the span is
  # under five minutes so no two ticks read alike. Raises nothing.
  def x_axis_ticks(observations, box)
    baseline = box[:bottom] + 16
    first = observations.first.observed_at
    span = observations.last.observed_at - first
    return [ time_tick(box[:left] + box[:width] / 2.0, baseline, first, span, "middle") ] unless span.positive?

    count = 4
    Array.new(count) do |index|
      fraction = index / (count - 1.0)
      anchor = index.zero? ? "start" : (index == count - 1 ? "end" : "middle")
      time_tick(box[:left] + fraction * box[:width], baseline, first + (span * fraction).round, span, anchor)
    end
  end

  # Contract: one x-axis tick at pixel `x` for `time` — the UTC label as the
  # no-JavaScript fallback plus the instant and the local shape the frontend
  # local_time controller writes. Raises nothing.
  def time_tick(x, y, time, span, anchor)
    { x: x.round(1),
      y: y,
      label: chart_time_label(time, span),
      utc: time.utc.iso8601,
      format: seconds_on_ticks?(span) ? "short-seconds" : "short",
      anchor: anchor }
  end

  # Contract: "25 Nov 09:00 UTC", or with seconds when the chart's whole
  # span is shorter than five minutes. Raises nothing.
  def chart_time_label(time, span)
    time.utc.strftime(seconds_on_ticks?(span) ? "%d %b %H:%M:%S UTC" : "%d %b %H:%M UTC")
  end

  # Contract: true when the chart's whole span is shorter than five minutes,
  # so ticks carry seconds and no two read alike. Raises nothing.
  def seconds_on_ticks?(span)
    span < 300
  end

  # Contract: up to five "nice" money values (steps of 1, 2, 5 × 10^n)
  # inside [low, high], each as [ value, pixel y ]. Raises nothing.
  def y_axis_ticks(low, high, y_of)
    step = nice_step((high - low) / 4.0)
    first = (low / step).ceil
    last = (high / step).floor
    (first..last).map { |multiple| [ (multiple * step).round, y_of.call((multiple * step).round) ] }.take(5)
  end

  # Contract: the smallest 1, 2, 5 × 10^n step at or above `raw` so about
  # four steps cover the domain, never below 1 (values are integer cents).
  # Returns 1 for non-positive input. Raises nothing.
  def nice_step(raw)
    return 1.0 if raw <= 0

    magnitude = 1.0
    magnitude *= 10 while magnitude * 10 <= raw
    magnitude /= 10 while magnitude > raw
    residual = raw / magnitude
    factor = if residual <= 1 then 1
    elsif residual <= 2 then 2
    elsif residual <= 5 then 5
    else 10
    end

    [ factor * magnitude, 1 ].max
  end

  # Contract: one sentence describing first → current price and the
  # target, for the chart's aria-label. Raises nothing.
  def chart_summary(observations, target_cents, currency, target_currency)
    first = observations.first
    last = observations.last
    series =
      if observations.size == 1
        "Single price reading of #{format_money(first.price_cents, currency)} at #{format_timestamp(first.observed_at)}."
      else
        "Price over time from #{format_money(first.price_cents, currency)} at #{format_timestamp(first.observed_at)} to #{format_money(last.price_cents, currency)} at #{format_timestamp(last.observed_at)}."
      end
    target = target_cents.present? ? " Target price #{format_money(target_cents, target_currency)}." : ""

    series + target
  end
end
