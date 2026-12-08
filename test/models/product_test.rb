require "test_helper"

class ProductTest < ActiveSupport::TestCase
  test "normalize_url canonicalizes dp URLs" do
    raw = "http://WWW.amazon.com.mx/Silla-Gamer/dp/B0MT01?tag=aff-20&ref=sr_1_1#reviews"
    assert_equal "https://www.amazon.com.mx/dp/B0MT01", Product.normalize_url(raw)

    gp = "https://amazon.com.mx/gp/product/B0MT02?psc=1"
    assert_equal "https://amazon.com.mx/gp/product/B0MT02", Product.normalize_url(gp)
  end

  test "normalize_url canonicalizes a hostless dp path" do
    assert_equal "https://www.amazon.com.mx/dp/B0IMPORT1", Product.normalize_url("/dp/B0IMPORT1/?coliid=I1")
  end

  test "source_url is normalized on assignment and before validation" do
    product = Product.new(title: "La silla gamer", source_url: "http://WWW.amazon.com.mx/Silla/dp/B0MT06?tag=aff")
    assert_equal "https://www.amazon.com.mx/dp/B0MT06", product.source_url

    product.source_url << "?ref=other"
    product.valid?

    assert_equal "https://www.amazon.com.mx/dp/B0MT06", product.source_url
  end

  test "source_url uniqueness rejects normalized duplicates" do
    Product.create!(title: "La silla gamer", source_url: "https://www.amazon.com.mx/Silla/dp/B0MT03?tag=aff")

    duplicate = Product.new(title: "Otra silla", source_url: "https://www.amazon.com.mx/Otra/dp/B0MT03?ref=other")

    refute duplicate.valid?
    assert duplicate.errors.of_kind?(:source_url, :taken)
  end

  test "price_change_cents is zero with one observation" do
    product = Product.create!(title: "La silla gamer", source_url: "https://www.amazon.com.mx/dp/B0MT04")
    product.price_observations.create!(price_cents: 249_900, currency: "MXN", observed_at: Time.utc(2026, 11, 24, 10))

    assert_equal 0, product.price_change_cents
  end

  test "current_price_cents follows latest observation" do
    product = Product.create!(title: "La silla gamer", source_url: "https://www.amazon.com.mx/dp/B0MT05")
    newest = product.price_observations.create!(price_cents: 239_900, currency: "MXN", observed_at: Time.utc(2026, 11, 25, 10))
    product.price_observations.create!(price_cents: 249_900, currency: "MXN", observed_at: Time.utc(2026, 11, 24, 10))

    assert_equal 239_900, product.current_price_cents
    assert_equal newest, product.current_observation
  end

  test "pending? is true only while the product has no reading and no recorded check" do
    product = Product.create!(title: "B0PEND01", source_url: "https://www.amazon.com.mx/dp/B0PEND01")

    assert product.pending?

    product.price_observations.create!(price_cents: 123_456, currency: "MXN", observed_at: Time.utc(2026, 12, 4, 10))

    refute product.pending?
  end

  test "pending? is false once a failed check is recorded" do
    product = Product.create!(title: "B0PEND02", source_url: "https://www.amazon.com.mx/dp/B0PEND02")
    product.record_failure!(message: "Scrape failed: unreadable page")

    refute product.pending?
  end

  test "status defaults to active on create" do
    product = Product.create!(title: "La silla gamer", source_url: "https://www.amazon.com.mx/dp/B0STAT01")

    assert_equal "active", product.status
  end

  test "checkable excludes paused products" do
    active = Product.create!(title: "Activo", source_url: "https://www.amazon.com.mx/dp/B0CHK01")
    paused = Product.create!(title: "Pausado", source_url: "https://www.amazon.com.mx/dp/B0CHK02", status: "paused")

    checkable = Product.checkable

    assert_kind_of ActiveRecord::Relation, checkable
    assert_includes checkable, active
    refute_includes checkable, paused
    assert checkable.all? { |product| product.status == "active" }
  end

  test "record_failure sets failure marker without observation" do
    product = Product.create!(title: "La silla gamer", source_url: "https://www.amazon.com.mx/dp/B0STAT03")
    at = current_time_usec

    assert_no_difference "PriceObservation.count" do
      assert product.record_failure!(message: "page unreachable", at: at)
    end

    product.reload
    assert_equal at, product.last_checked_at
    assert_equal at, product.last_scrape_failed_at
    assert_equal "page unreachable", product.last_scrape_error
  end

  test "record_success clears failure marker" do
    product = Product.create!(title: "La silla gamer", source_url: "https://www.amazon.com.mx/dp/B0STAT04")
    product.record_failure!(message: "captcha page", at: current_time_usec)
    at = current_time_usec

    assert product.record_success!(at: at)

    product.reload
    assert_equal at, product.last_checked_at
    assert_nil product.last_scrape_failed_at
    assert_nil product.last_scrape_error
  end

  test "target_text setter parses valid price to cents" do
    product = Product.new(title: "Pantalla de oferta", source_url: "https://www.amazon.com.mx/dp/B0TGT001")

    product.target_text = "3000.00"

    assert_equal 300_000, product.target_price_cents
    assert_equal "MXN", product.target_currency
    assert product.target_set?
    assert product.valid?
    assert_equal "3000.00", product.target_text
  end

  test "target_text blank clears the target" do
    product = Product.create!(title: "Pantalla de oferta", source_url: "https://www.amazon.com.mx/dp/B0TGT002")
    product.target_text = "3000.00"
    product.save!

    product.target_text = ""

    assert_nil product.target_price_cents
    assert_nil product.target_text
    refute product.target_set?
    assert product.valid?
  end

  test "target rejects zero and negative cents" do
    product = Product.new(title: "Pantalla de oferta", source_url: "https://www.amazon.com.mx/dp/B0TGT003")

    product.target_text = "0"
    refute product.valid?
    assert_match(/positive price/, product.errors[:target_text].join(" "))

    product.target_text = "-50"
    refute product.valid?
    assert_match(/positive price/, product.errors[:target_text].join(" "))

    product.target_text = "no es un precio"
    refute product.valid?
    assert_match(/positive price/, product.errors[:target_text].join(" "))
  end

  test "target_hit_by? hits at or below target only" do
    product = Product.new(title: "Pantalla de oferta", source_url: "https://www.amazon.com.mx/dp/B0TGT004")
    product.target_text = "3000.00"

    assert product.target_hit_by?(300_000)
    assert product.target_hit_by?(299_999)
    refute product.target_hit_by?(300_001)
    refute product.target_hit_by?(nil)

    product.target_text = ""
    refute product.target_hit_by?(100)
  end

  test "has_unread_alert? reflects unread alerts" do
    product = Product.create!(title: "Pantalla de oferta", source_url: "https://www.amazon.com.mx/dp/B0TGT005")

    refute product.has_unread_alert?

    alert = product.alerts.create!(price_cents: 279_900, currency: "MXN", target_cents: 300_000)
    assert product.has_unread_alert?

    alert.update!(read_at: Time.current.utc)
    refute product.has_unread_alert?
  end

  test "pause! moves active to paused" do
    product = Product.create!(title: "Bocina pausable", source_url: "https://www.amazon.com.mx/dp/B0PAUSE01")

    assert product.pause!

    assert_equal "paused", product.reload.status
  end

  test "resume! moves paused to active" do
    product = Product.create!(title: "Bocina pausable", source_url: "https://www.amazon.com.mx/dp/B0PAUSE01", status: "paused")

    assert product.resume!

    assert_equal "active", product.reload.status
  end

  test "pause! is idempotent on already paused" do
    product = Product.create!(title: "Bocina pausable", source_url: "https://www.amazon.com.mx/dp/B0PAUSE01", status: "paused")

    assert product.pause!

    assert_equal "paused", product.reload.status
  end

  test "destroy removes observations and alerts" do
    product = Product.create!(title: "Consola para remover", source_url: "https://www.amazon.com.mx/dp/B0REMOVE9")
    observation = product.price_observations.create!(price_cents: 499_900, currency: "MXN", observed_at: Time.utc(2026, 11, 25, 10))
    alert = product.alerts.create!(price_cents: 479_900, currency: "MXN", target_cents: 500_000)

    assert_difference "Product.count", -1 do
      assert_difference "PriceObservation.count", -1 do
        assert_difference "Alert.count", -1 do
          product.destroy
        end
      end
    end

    refute PriceObservation.exists?(observation.id)
    refute Alert.exists?(alert.id)
  end

  test "sorted_by change ascending puts the biggest drop first" do
    drop = product_with_readings("B0SORT01", 400_000, 300_000)
    flat = product_with_readings("B0SORT02", 150_000)
    hike = product_with_readings("B0SORT03", 100_000, 200_000)

    assert_equal [ drop.id, flat.id, hike.id ], Product.where(id: [ drop.id, flat.id, hike.id ]).sorted_by("change", "asc").pluck(:id)
  end

  test "sorted_by change descending puts the biggest hike first" do
    drop = product_with_readings("B0SORT04", 400_000, 300_000)
    hike = product_with_readings("B0SORT05", 100_000, 200_000)

    assert_equal [ hike.id, drop.id ], Product.where(id: [ hike.id, drop.id ]).sorted_by("change", "desc").pluck(:id)
  end

  test "sorted_by change treats a single reading as zero change" do
    pending = Product.create!(title: "B0SORT06", source_url: "https://www.amazon.com.mx/dp/B0SORT06")
    single = product_with_readings("B0SORT07", 150_000)
    drop = product_with_readings("B0SORT08", 400_000, 300_000)

    assert_equal [ drop.id, pending.id, single.id ], Product.where(id: [ drop.id, pending.id, single.id ]).sorted_by("change", "asc").pluck(:id)
  end

  test "sorted_by price ascending puts the cheapest current price first" do
    cheap = product_with_readings("B0SORT09", 100_000)
    pricey = product_with_readings("B0SORT10", 500_000)

    assert_equal [ cheap.id, pricey.id ], Product.where(id: [ cheap.id, pricey.id ]).sorted_by("price", "asc").pluck(:id)
  end

  test "sorted_by title ascending sorts alphabetically ignoring case" do
    b = product_with_readings("B0SORT11", 100_000, title: "Banana")
    a = product_with_readings("B0SORT12", 100_000, title: "apple")

    assert_equal [ a.id, b.id ], Product.where(id: [ a.id, b.id ]).sorted_by("title", "asc").pluck(:id)
  end

  test "sorted_by newest keeps newest first" do
    older = product_with_readings("B0SORT13", 100_000)
    newer = product_with_readings("B0SORT14", 100_000)

    assert_equal [ newer.id, older.id ], Product.where(id: [ newer.id, older.id ]).sorted_by("newest", "desc").pluck(:id)
  end

  test "default_sort_direction is desc only for newest" do
    assert_equal "asc", Product.default_sort_direction("change")
    assert_equal "asc", Product.default_sort_direction("price")
    assert_equal "asc", Product.default_sort_direction("title")
    assert_equal "desc", Product.default_sort_direction("newest")
  end

  private

  # SQLite stores datetime columns with microsecond precision, so trim the
  # sub-microsecond part before a timestamp is compared after a DB round-trip.
  def current_time_usec
    now = Time.current.utc
    now.change(usec: now.usec)
  end

  def product_with_readings(code, *prices, title: "B0SORT")
    product = Product.create!(title: title, source_url: "https://www.amazon.com.mx/dp/#{code}")
    prices.each_with_index do |cents, i|
      product.price_observations.create!(price_cents: cents, currency: "MXN", observed_at: Time.utc(2026, 12, 1, 10 + i))
    end
    product
  end

  test "store_url returns only https URLs" do
    assert_equal "https://www.amazon.com.mx/dp/B0EXAMPLE1", products(:added_product).store_url
    # instantiate loads a raw row, skipping the normalizer, like a bad DB value would.
    assert_nil Product.instantiate("source_url" => "javascript:alert(1)").store_url
  end
end
