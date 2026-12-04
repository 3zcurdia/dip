require "test_helper"

class Products::FetchJobTest < ActiveSupport::TestCase
  setup do
    Nojx::Client.default_bin = Rails.root.join("test/support/bin/fake_nojx").to_s
  end

  teardown do
    Nojx::Client.default_bin = nil
  end

  test "replaces the placeholder with the scraped title, image and first observation" do
    product = Products::Create.call(url: "https://www.amazon.com.mx/Silla-Gamer/dp/B0GOOD?tag=aff")
    assert_equal "B0GOOD", product.title
    assert product.pending?

    assert_difference -> { product.price_observations.count }, 1 do
      Products::FetchJob.perform_now(product.id)
    end

    product.reload
    assert_equal "La silla gamer", product.title
    assert_equal "https://m.media-amazon.com/images/I/example1.jpg", product.image_url
    assert_equal 123_456, product.current_price_cents
    assert product.last_checked_at.present?
    assert_nil product.last_scrape_failed_at
    assert_nil product.last_scrape_error
    refute product.pending?
  end

  test "records the failure and keeps the product when the page cannot be read" do
    product = Products::Create.call(url: "https://www.amazon.com.mx/dp/B0FAIL")
    assert product.persisted?

    assert_no_difference -> { product.price_observations.count } do
      Products::FetchJob.perform_now(product.id)
    end

    product.reload
    assert product.persisted?
    assert product.last_scrape_failed_at.present?
    assert_match(/scrape/i, product.last_scrape_error)
    assert_equal "B0FAIL", product.title
    refute product.pending?
  end

  test "records the failure when the page yields no readable price" do
    product = Products::Create.call(url: "https://www.amazon.com.mx/dp/B0BADPRICE01")

    assert_no_difference -> { product.price_observations.count } do
      Products::FetchJob.perform_now(product.id)
    end

    product.reload
    assert product.last_scrape_failed_at.present?
    assert_match(/price/i, product.last_scrape_error)
    refute product.pending?
  end

  test "does nothing when the product was removed while queued" do
    product = Products::Create.call(url: "https://www.amazon.com.mx/dp/B0GONE01")
    product.destroy

    assert_no_difference [ "Product.count", "PriceObservation.count" ] do
      Products::FetchJob.perform_now(product.id)
    end
  end
end
