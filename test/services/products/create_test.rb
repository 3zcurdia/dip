require "test_helper"

class Products::CreateTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  test "saves the product with a placeholder title and enqueues its first read" do
    product = nil

    assert_difference "Product.count", 1 do
      assert_no_difference "PriceObservation.count" do
        assert_enqueued_with(job: Products::FetchJob) do
          product = Products::Create.call(url: "https://www.amazon.com.mx/Silla-Gamer/dp/B0GOOD?tag=aff")
        end
      end
    end

    assert product.persisted?
    assert product.errors.empty?
    assert_equal "B0GOOD", product.title
    assert_equal "https://www.amazon.com.mx/dp/B0GOOD", product.source_url
    assert_nil product.image_url
    assert_nil product.current_price_cents
    assert product.pending?
  end

  test "saves nothing and errors on duplicate URL" do
    Product.create!(title: "Duplicado existente", source_url: "https://www.amazon.com.mx/dp/B0DUPE99")
    product = nil

    assert_no_difference "Product.count" do
      assert_no_enqueued_jobs do
        product = Products::Create.call(url: "https://www.amazon.com.mx/Otra-Silla/dp/B0DUPE99?ref=dup")
      end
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
