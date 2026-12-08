require "test_helper"

class Prices::CheckJobTest < ActiveSupport::TestCase
  setup do
    Nojx::Client.default_bin = Rails.root.join("test/support/bin/fake_nojx").to_s
    @saved_sleep = Prices::CheckJob::SLEEP_BETWEEN_SCRAPES
    Prices::CheckJob.send(:remove_const, :SLEEP_BETWEEN_SCRAPES)
    Prices::CheckJob.const_set(:SLEEP_BETWEEN_SCRAPES, 0)
  end

  teardown do
    Prices::CheckJob.send(:remove_const, :SLEEP_BETWEEN_SCRAPES)
    Prices::CheckJob.const_set(:SLEEP_BETWEEN_SCRAPES, @saved_sleep)
    Nojx::Client.default_bin = nil
  end

  test "sweep appends one observation per checkable product" do
    first = Product.create!(title: "Cafetera uno", source_url: "https://www.amazon.com.mx/dp/B0SWEEP01")
    second = Product.create!(title: "Cafetera dos", source_url: "https://www.amazon.com.mx/dp/B0SWEEP02")

    assert_difference -> { first.price_observations.count }, 1 do
      assert_difference -> { second.price_observations.count }, 1 do
        Prices::CheckJob.perform_now
      end
    end

    assert_equal 123_456, first.reload.current_price_cents
    assert_equal 123_456, second.reload.current_price_cents
    assert first.last_checked_at.present?
    assert second.last_checked_at.present?
  end

  test "sweep skips paused products" do
    paused = Product.create!(title: "Cafetera pausada", source_url: "https://www.amazon.com.mx/dp/B0SWEEP03", status: "paused")

    assert_no_difference -> { paused.price_observations.count } do
      Prices::CheckJob.perform_now
    end

    paused.reload
    assert_nil paused.last_checked_at
    assert_nil paused.last_scrape_failed_at
    assert_nil paused.last_scrape_error
  end

  test "sweep records failure and continues past a failing product" do
    failing = Product.create!(title: "Molino de cafe", source_url: "https://www.amazon.com.mx/dp/B0FAIL20")
    later = Product.create!(title: "Cafetera posterior", source_url: "https://www.amazon.com.mx/dp/B0SWEEP04")

    assert_no_difference -> { failing.price_observations.count } do
      assert_difference -> { later.price_observations.count }, 1 do
        Prices::CheckJob.perform_now
      end
    end

    failing.reload
    assert failing.last_scrape_failed_at.present?
    assert failing.last_scrape_error.present?
    assert_nil failing.current_price_cents

    later.reload
    assert_equal 123_456, later.current_price_cents
    assert_nil later.last_scrape_failed_at
  end

  test "later sweeps keep the first and last observation while the price is unchanged" do
    product = Product.create!(title: "Cafetera espresso", source_url: "https://www.amazon.com.mx/dp/B0SWEEP05")

    assert_difference -> { product.price_observations.count }, 1 do
      Prices::CheckJob.perform_now
    end
    assert_difference -> { product.price_observations.count }, 1 do
      Prices::CheckJob.perform_now
    end

    last = product.price_observations.chronological.last
    first_checked_at = product.reload.last_checked_at
    assert first_checked_at.present?

    travel 1.minute do
      assert_no_difference -> { product.price_observations.count } do
        Prices::CheckJob.perform_now
      end
    end

    product.reload
    assert_equal last.id, product.price_observations.chronological.last.id
    assert product.last_checked_at > first_checked_at
    assert_nil product.last_scrape_failed_at
    assert_nil product.last_scrape_error
  end

  test "sweep raises alerts only for checkable hits" do
    checkable = Product.create!(title: "Pantalla activa", source_url: "https://www.amazon.com.mx/dp/B0SWEEP10")
    checkable.target_text = "3000.00"
    checkable.save!
    paused = Product.create!(title: "Pantalla pausada", source_url: "https://www.amazon.com.mx/dp/B0SWEEP11", status: "paused")
    paused.target_text = "3000.00"
    paused.save!

    assert_difference -> { checkable.alerts.count }, 1 do
      assert_no_difference -> { paused.alerts.count } do
        Prices::CheckJob.perform_now
      end
    end

    alert = checkable.alerts.sole
    assert_equal 123_456, alert.price_cents
    assert_equal 300_000, alert.target_cents
    assert_nil alert.read_at
    assert_equal 0, paused.alerts.count
  end

  test "sweep skips a product paused in 004" do
    pausable = products(:pausable_watch)
    assert pausable.pause!

    assert_no_difference -> { pausable.price_observations.count } do
      Prices::CheckJob.perform_now
    end

    pausable.reload
    assert_equal "paused", pausable.status
    assert_nil pausable.last_checked_at
  end

  test "sweep checks a resumed product again" do
    pausable = products(:pausable_watch)
    pausable.pause!
    assert pausable.resume!

    assert_difference -> { pausable.price_observations.count }, 1 do
      Prices::CheckJob.perform_now
    end

    pausable.reload
    assert_equal "active", pausable.status
    assert pausable.last_checked_at.present?
  end
end
