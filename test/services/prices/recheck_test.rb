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

  test "refreshes title and image from the page" do
    product = Product.create!(title: "B0TITLE01", source_url: "https://www.amazon.com.mx/dp/B0TITLE01")

    Prices::Recheck.call(product: product)

    product.reload
    assert_equal "La silla gamer", product.title
    assert_equal "https://m.media-amazon.com/images/I/example1.jpg", product.image_url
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

  test "creates one unread alert when price hits target" do
    product = Product.create!(title: "Pantalla de oferta", source_url: "https://www.amazon.com.mx/dp/B0HIT01")
    product.target_text = "3000.00"
    product.save!

    assert_difference -> { product.alerts.count }, 1 do
      Prices::Recheck.call(product: product)
    end

    alert = product.alerts.sole
    assert_equal 123_456, alert.price_cents
    assert_equal "MXN", alert.currency
    assert_equal 300_000, alert.target_cents
    assert_nil alert.read_at
  end

  test "creates no duplicate while an unread alert exists" do
    product = Product.create!(title: "Pantalla de oferta", source_url: "https://www.amazon.com.mx/dp/B0HIT02")
    product.target_text = "3000.00"
    product.save!
    product.alerts.create!(price_cents: 279_900, currency: "MXN", target_cents: 300_000)

    assert_no_difference -> { product.alerts.count } do
      Prices::Recheck.call(product: product)
    end

    assert_equal 1, product.alerts.count
    assert_equal 1, product.alerts.unread.count
  end

  test "creates a new alert after the prior alert was read" do
    product = Product.create!(title: "Pantalla de oferta", source_url: "https://www.amazon.com.mx/dp/B0HIT03")
    product.target_text = "3000.00"
    product.save!
    product.alerts.create!(price_cents: 279_900, currency: "MXN", target_cents: 300_000, read_at: Time.current.utc)

    assert_difference -> { product.alerts.count }, 1 do
      Prices::Recheck.call(product: product)
    end

    assert_equal 1, product.alerts.unread.count
    assert_equal 2, product.alerts.count
  end

  test "creates no alert when price is above target" do
    product = Product.create!(title: "Pantalla cara", source_url: "https://www.amazon.com.mx/dp/B0HIT04")
    product.target_text = "1000.00"
    product.save!

    assert_no_difference -> { product.alerts.count } do
      Prices::Recheck.call(product: product)
    end

    assert_equal 123_456, product.reload.current_price_cents
  end

  test "creates no alert and records failure on scrape failure" do
    product = Product.create!(title: "Molino de cafe", source_url: "https://www.amazon.com.mx/dp/B0FAIL30")
    product.target_text = "3000.00"
    product.save!

    assert_no_difference -> { product.alerts.count } do
      assert_nil Prices::Recheck.call(product: product)
    end

    product.reload
    assert product.last_scrape_failed_at.present?
    assert product.last_scrape_error.present?
  end

  test "creates no alert for a product with no target" do
    product = Product.create!(title: "Teclado simple", source_url: "https://www.amazon.com.mx/dp/B0HIT05")

    assert_no_difference -> { product.alerts.count } do
      Prices::Recheck.call(product: product)
    end

    assert_equal 123_456, product.reload.current_price_cents
  end

  test "broadcasts a replace of the product card to the products stream on success" do
    product = Product.create!(title: "Cafetera", source_url: "https://www.amazon.com.mx/dp/B0BROAD01")

    streams = capture_turbo_stream_broadcasts("products") do
      Prices::Recheck.call(product: product)
    end

    assert_equal 1, streams.size
    assert_equal "replace", streams.first["action"]
    assert_equal dom_id(product), streams.first["target"]
  end

  test "broadcasts a refresh of the product show page on success" do
    product = Product.create!(title: "Cafetera", source_url: "https://www.amazon.com.mx/dp/B0BROAD02")

    streams = capture_turbo_stream_broadcasts(product) do
      Prices::Recheck.call(product: product)
    end

    assert_equal 1, streams.size
    assert_equal "refresh", streams.first["action"]
  end

  test "broadcasts the failure on the products and product streams" do
    product = Product.create!(title: "Molino", source_url: "https://www.amazon.com.mx/dp/B0FAIL11")

    assert_turbo_stream_broadcasts "products", count: 1 do
      assert_turbo_stream_broadcasts product, count: 1 do
        assert_nil Prices::Recheck.call(product: product)
      end
    end
  end

  test "keeps the first and last observation while the price is unchanged" do
    product = Product.create!(title: "Cafetera", source_url: "https://www.amazon.com.mx/dp/B0SAME10")

    travel_to Time.utc(2026, 12, 7, 10) do
      Prices::Recheck.call(product: product)
    end
    travel_to Time.utc(2026, 12, 7, 11) do
      Prices::Recheck.call(product: product)
    end
    travel_to Time.utc(2026, 12, 7, 12) do
      Prices::Recheck.call(product: product)
    end

    first, last = product.price_observations.chronological.to_a

    assert_equal 2, product.price_observations.count
    assert_equal 123_456, first.price_cents
    assert_equal 123_456, last.price_cents
    assert_equal Time.utc(2026, 12, 7, 10), first.observed_at.utc
    assert_equal Time.utc(2026, 12, 7, 12), last.observed_at.utc
  end

  test "records a new observation when the price changes" do
    product = Product.create!(title: "Cafetera", source_url: "https://www.amazon.com.mx/dp/B0PRICE01")

    Prices::Recheck.call(product: product)
    with_fake_price "$999.00" do
      Prices::Recheck.call(product: product)
    end

    first, last = product.price_observations.chronological.to_a

    assert_equal 2, product.price_observations.count
    assert_equal 123_456, first.price_cents
    assert_equal 99_900, last.price_cents
    assert_equal 99_900, product.reload.current_price_cents
  end

  test "clears a recorded failure when the price is unchanged" do
    product = Product.create!(title: "Cafetera", source_url: "https://www.amazon.com.mx/dp/B0SAME20")

    Prices::Recheck.call(product: product)
    product.record_failure!(message: "Scrape failed: temporary")

    Prices::Recheck.call(product: product)

    product.reload
    assert_nil product.last_scrape_failed_at
    assert_nil product.last_scrape_error
    assert product.last_checked_at.present?
    assert_equal 2, product.price_observations.count
  end

  test "creates no second alert while an unread alert exists and the price is unchanged" do
    product = Product.create!(title: "Pantalla de oferta", source_url: "https://www.amazon.com.mx/dp/B0HIT06")
    product.target_text = "3000.00"
    product.save!

    Prices::Recheck.call(product: product)
    assert_equal 1, product.alerts.unread.count

    assert_no_difference -> { product.alerts.count } do
      Prices::Recheck.call(product: product)
    end

    assert_equal 1, product.alerts.unread.count
  end

  test "creates a new alert for a repeated price after the prior alert was read" do
    product = Product.create!(title: "Pantalla de oferta", source_url: "https://www.amazon.com.mx/dp/B0HIT07")
    product.target_text = "3000.00"
    product.save!

    Prices::Recheck.call(product: product)
    product.alerts.sole.update!(read_at: Time.current.utc)

    assert_difference -> { product.alerts.count }, 1 do
      Prices::Recheck.call(product: product)
    end

    assert_equal 123_456, product.alerts.last.price_cents
    assert_equal 1, product.alerts.unread.count
  end

  test "broadcasts a replace of the product card when the price is unchanged" do
    product = Product.create!(title: "Cafetera", source_url: "https://www.amazon.com.mx/dp/B0BROAD03")
    Prices::Recheck.call(product: product)

    streams = capture_turbo_stream_broadcasts("products") do
      Prices::Recheck.call(product: product)
    end

    assert_equal 1, streams.size
    assert_equal "replace", streams.first["action"]
    assert_equal dom_id(product), streams.first["target"]
  end
end
