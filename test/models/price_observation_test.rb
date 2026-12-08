require "test_helper"

class PriceObservationTest < ActiveSupport::TestCase
  setup do
    @product = Product.create!(title: "Cafetera espresso", source_url: "https://www.amazon.com.mx/dp/B0OBS01")
  end

  test "record_reading inserts the product's first reading" do
    observation = record_reading(price_cents: 123_456, observed_at: Time.utc(2026, 12, 7, 10))

    assert observation.persisted?
    assert_equal 123_456, observation.price_cents
    assert_equal "MXN", observation.currency
    assert_equal Time.utc(2026, 12, 7, 10), observation.observed_at.utc
    assert_equal [ observation ], @product.price_observations.chronological.to_a
  end

  test "record_reading adds the run's last reading when the price repeats" do
    first = record_reading(price_cents: 123_456, observed_at: Time.utc(2026, 12, 7, 10))
    last = record_reading(price_cents: 123_456, observed_at: Time.utc(2026, 12, 7, 11))

    assert_not_equal first.id, last.id
    assert_equal 2, @product.price_observations.count
    assert_equal [ first, last ], @product.price_observations.chronological.to_a
  end

  test "record_reading moves the run's last reading when the price repeats again" do
    first = record_reading(price_cents: 123_456, observed_at: Time.utc(2026, 12, 7, 10))
    last = record_reading(price_cents: 123_456, observed_at: Time.utc(2026, 12, 7, 11))
    moved = record_reading(price_cents: 123_456, observed_at: Time.utc(2026, 12, 7, 12))

    assert_equal last.id, moved.id
    assert_equal 2, @product.price_observations.count
    assert_equal Time.utc(2026, 12, 7, 12), moved.reload.observed_at.utc
    assert_equal Time.utc(2026, 12, 7, 10), first.reload.observed_at.utc
  end

  test "record_reading starts a new run when the price changes" do
    first = record_reading(price_cents: 123_456, observed_at: Time.utc(2026, 12, 7, 10))
    second = record_reading(price_cents: 99_900, observed_at: Time.utc(2026, 12, 7, 11))

    assert_not_equal first.id, second.id
    assert_equal 2, @product.price_observations.count
    assert_equal 99_900, @product.price_observations.chronological.last.price_cents
  end

  test "record_reading starts a new run when an earlier price returns" do
    record_reading(price_cents: 123_456, observed_at: Time.utc(2026, 12, 7, 10))
    record_reading(price_cents: 99_900, observed_at: Time.utc(2026, 12, 7, 11))
    returned = record_reading(price_cents: 123_456, observed_at: Time.utc(2026, 12, 7, 12))

    assert_equal 3, @product.price_observations.count
    assert_equal Time.utc(2026, 12, 7, 12), returned.observed_at.utc
  end

  test "record_reading raises on an invalid reading" do
    assert_raises(ActiveRecord::RecordInvalid) do
      record_reading(price_cents: 0, observed_at: Time.utc(2026, 12, 7, 10))
    end
  end

  test "collapse_runs keeps the first and last reading of each run" do
    [ 123_456, 123_456, 123_456, 99_900, 99_900 ].each_with_index do |price_cents, index|
      @product.price_observations.create!(
        price_cents: price_cents,
        currency: "MXN",
        observed_at: Time.utc(2026, 12, 7, 10 + index)
      )
    end

    assert_equal 1, PriceObservation.collapse_runs

    kept = @product.price_observations.chronological.map do |observation|
      [ observation.price_cents, observation.observed_at.utc ]
    end
    assert_equal [
      [ 123_456, Time.utc(2026, 12, 7, 10) ],
      [ 123_456, Time.utc(2026, 12, 7, 12) ],
      [ 99_900, Time.utc(2026, 12, 7, 13) ],
      [ 99_900, Time.utc(2026, 12, 7, 14) ]
    ], kept
  end

  test "collapse_runs is safe to run twice" do
    [ 123_456, 123_456, 123_456 ].each_with_index do |price_cents, index|
      @product.price_observations.create!(
        price_cents: price_cents,
        currency: "MXN",
        observed_at: Time.utc(2026, 12, 7, 10 + index)
      )
    end

    assert_equal 1, PriceObservation.collapse_runs
    assert_equal 0, PriceObservation.collapse_runs
    assert_equal 2, @product.price_observations.count
  end

  test "collapse_runs leaves runs of one and two readings alone" do
    x_first = record_reading(price_cents: 123_456, observed_at: Time.utc(2026, 12, 7, 10))
    x_second = record_reading(price_cents: 123_456, observed_at: Time.utc(2026, 12, 7, 11))
    y_only = record_reading(price_cents: 99_900, observed_at: Time.utc(2026, 12, 7, 12))

    assert_equal 0, PriceObservation.collapse_runs
    assert_equal [ x_first, x_second, y_only ], @product.price_observations.chronological.to_a
  end

  test "collapse_runs never merges runs across products" do
    other = Product.create!(title: "Molino de cafe", source_url: "https://www.amazon.com.mx/dp/B0OBS02")

    [ 123_456, 123_456, 123_456 ].each_with_index do |price_cents, index|
      @product.price_observations.create!(
        price_cents: price_cents,
        currency: "MXN",
        observed_at: Time.utc(2026, 12, 7, 10 + index)
      )
    end
    [ 123_456, 123_456 ].each_with_index do |price_cents, index|
      other.price_observations.create!(
        price_cents: price_cents,
        currency: "MXN",
        observed_at: Time.utc(2026, 12, 7, 10 + index)
      )
    end

    assert_equal 1, PriceObservation.collapse_runs
    assert_equal 2, @product.price_observations.count
    assert_equal 2, other.price_observations.count
  end

  private

  def record_reading(price_cents:, observed_at:, currency: "MXN")
    PriceObservation.record_reading(
      product: @product,
      price_cents: price_cents,
      currency: currency,
      observed_at: observed_at
    )
  end
end
