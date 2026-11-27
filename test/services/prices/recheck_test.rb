require "test_helper"

class Prices::RecheckTest < ActiveSupport::TestCase
  setup do
    Nojx::Client.default_bin = Rails.root.join("test/support/bin/fake_nojx").to_s
  end

  teardown do
    Nojx::Client.default_bin = nil
  end

  test "appends an observation and clears failure on success" do
    product = Product.create!(title: "Cafetera espresso", source_url: "https://www.amazon.com.mx/dp/B0GOOD10")
    product.record_failure!(message: "earlier failure")
    observation = nil

    assert_difference -> { product.price_observations.count }, 1 do
      observation = Prices::Recheck.call(product: product)
    end

    assert_equal 123_456, observation.price_cents
    assert_equal "MXN", observation.currency
    assert observation.observed_at.present?

    product.reload
    assert_equal 123_456, product.current_price_cents
    assert_nil product.last_scrape_failed_at
    assert_nil product.last_scrape_error
    assert product.last_checked_at.present?
  end

  test "records failure and appends nothing when scrape returns nil" do
    product = Product.create!(title: "Molino de cafe", source_url: "https://www.amazon.com.mx/dp/B0FAIL10")

    assert_no_difference -> { product.price_observations.count } do
      assert_nil Prices::Recheck.call(product: product)
    end

    product.reload
    assert product.last_scrape_failed_at.present?
    assert product.last_scrape_error.present?
    assert product.last_checked_at.present?
    assert_nil product.current_price_cents
  end

  test "records failure and appends nothing on unparseable price" do
    product = Product.create!(title: "Cafetera", source_url: "https://www.amazon.com.mx/dp/B0BADPRICE01")

    assert_no_difference -> { product.price_observations.count } do
      assert_nil Prices::Recheck.call(product: product)
    end

    product.reload
    assert_match(/price/i, product.last_scrape_error)
    assert product.last_scrape_failed_at.present?
  end

  test "treats captcha page with no price as failure not a price" do
    product = Product.create!(title: "Cafetera espresso", source_url: "https://www.amazon.com.mx/dp/B0CAPTCHA01")
    product.price_observations.create!(price_cents: 159_900, currency: "MXN", observed_at: Time.current.utc)

    assert_no_difference -> { product.price_observations.count } do
      assert_nil Prices::Recheck.call(product: product)
    end

    product.reload
    assert_equal 159_900, product.current_price_cents
    assert product.last_scrape_failed_at.present?
    assert product.last_scrape_error.present?
  end
end
