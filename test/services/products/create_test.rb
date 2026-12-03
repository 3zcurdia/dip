require "test_helper"

class Products::CreateTest < ActiveSupport::TestCase
  setup do
    Nojx::Client.default_bin = Rails.root.join("test/support/bin/fake_nojx").to_s
  end

  teardown do
    Nojx::Client.default_bin = nil
  end

  test "creates product plus first observation on valid scrape" do
    product = nil

    assert_difference "Product.count", 1 do
      assert_difference "PriceObservation.count", 1 do
        product = Products::Create.call(url: "https://www.amazon.com.mx/Silla-Gamer/dp/B0GOOD?tag=aff")
      end
    end

    assert product.persisted?
    assert_equal "La silla gamer", product.title
    assert_equal "https://www.amazon.com.mx/dp/B0GOOD", product.source_url
    assert_equal "https://m.media-amazon.com/images/I/example1.jpg", product.image_url

    observation = product.price_observations.sole
    assert_equal 123_456, observation.price_cents
    assert_equal "MXN", observation.currency
    assert observation.observed_at.present?
  end

  test "saves nothing and errors on scrape failure" do
    product = nil

    assert_no_difference [ "Product.count", "PriceObservation.count" ] do
      product = Products::Create.call(url: "https://www.amazon.com.mx/dp/B0FAIL")
    end

    refute product.persisted?
    assert_equal "https://www.amazon.com.mx/dp/B0FAIL", product.source_url
    assert_match(/scrape/i, product.errors[:base].join(" "))
  end

  test "saves nothing and errors on duplicate URL" do
    Product.create!(title: "Duplicado existente", source_url: "https://www.amazon.com.mx/dp/B0DUPE99")
    product = nil

    assert_no_difference "Product.count" do
      product = Products::Create.call(url: "https://www.amazon.com.mx/Otra-Silla/dp/B0DUPE99?ref=dup")
    end

    refute product.persisted?
    assert_match(/already/, product.errors[:source_url].join(" "))
  end

  test "saves nothing and errors on malformed URL" do
    product = nil

    assert_no_difference "Product.count" do
      product = Products::Create.call(url: "not a valid url")
    end

    refute product.persisted?
    assert_match(/amazon\.com\.mx product page/, product.errors[:source_url].join(" "))
  end

  test "saves nothing and errors on non amazon mx URL" do
    product = nil

    assert_no_difference "Product.count" do
      product = Products::Create.call(url: "https://example.com/dp/B0GOOD")
    end

    refute product.persisted?
    assert_match(/amazon\.com\.mx product page/, product.errors[:source_url].join(" "))

    assert_no_difference "Product.count" do
      product = Products::Create.call(url: "https://www.amazon.com.mx/s?k=silla")
    end

    refute product.persisted?
    assert_match(/amazon\.com\.mx product page/, product.errors[:source_url].join(" "))
  end

  test "creates product with valid optional target" do
    product = nil

    assert_difference "Product.count", 1 do
      product = Products::Create.call(url: "https://www.amazon.com.mx/Silla/dp/B0TGT010", target_text: "3000.00")
    end

    assert product.persisted?
    assert_equal 300_000, product.target_price_cents
    assert_equal "MXN", product.target_currency
    assert product.target_set?
    assert product.errors.empty?
  end

  test "saves nothing and errors on invalid target text" do
    product = nil

    assert_no_difference [ "Product.count", "PriceObservation.count" ] do
      product = Products::Create.call(url: "https://www.amazon.com.mx/dp/B0TGT011", target_text: "0")
    end

    refute product.persisted?
    assert_match(/positive price/, product.errors[:target_text].join(" "))
  end
end
