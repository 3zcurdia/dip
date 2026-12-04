require "test_helper"

class Wishlists::ImportTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup do
    Nojx::Client.default_bin = Rails.root.join("test/support/bin/fake_nojx").to_s
    @saved_sleep = Wishlists::Import::SLEEP_BETWEEN_PAGES
    Wishlists::Import.send(:remove_const, :SLEEP_BETWEEN_PAGES)
    Wishlists::Import.const_set(:SLEEP_BETWEEN_PAGES, 0)
  end

  teardown do
    Wishlists::Import.send(:remove_const, :SLEEP_BETWEEN_PAGES)
    Wishlists::Import.const_set(:SLEEP_BETWEEN_PAGES, @saved_sleep)
    Nojx::Client.default_bin = nil
  end

  test "normalize_list_url canonicalizes a share link to the list URL" do
    raw = "HTTPS://WWW.Amazon.com.mx/hz/wishlist/ls/WISHLIST1/?share=1#lista"

    assert_equal "https://www.amazon.com.mx/hz/wishlist/ls/WISHLIST1", Wishlists::Import.normalize_list_url(raw)
  end

  test "normalize_list_url prefixes amazon.com.mx on a hostless list path" do
    normalized = Wishlists::Import.normalize_list_url("/hz/wishlist/ls/WISHLIST1?coliid=I1")

    assert_equal "https://www.amazon.com.mx/hz/wishlist/ls/WISHLIST1", normalized
  end

  test "normalize_list_url returns nil for anything that is not an amazon.com.mx list URL" do
    assert_nil Wishlists::Import.normalize_list_url("https://www.amazon.com.mx/dp/B0EXAMPLE1")
    assert_nil Wishlists::Import.normalize_list_url("https://www.amazon.com/hz/wishlist/ls/WISHLIST1")
    assert_nil Wishlists::Import.normalize_list_url("")
    assert_nil Wishlists::Import.normalize_list_url(nil)
  end

  test "creates a tracked product for every list item and enqueues its first read" do
    url = "https://www.amazon.com.mx/hz/wishlist/ls/WISHLIST1"

    assert_difference "Product.count", 3 do
      assert_no_difference "PriceObservation.count" do
        assert_enqueued_jobs 3, only: Products::FetchJob do
          Wishlists::Import.call(url: url)
        end
      end
    end

    product = Product.find_by!(source_url: "https://www.amazon.com.mx/dp/B0IMPORT1")
    assert_equal "B0IMPORT1", product.title
    assert product.pending?
  end

  test "walks every page of the list" do
    Wishlists::Import.call(url: "https://www.amazon.com.mx/hz/wishlist/ls/WISHLIST1")

    assert Product.exists?(source_url: "https://www.amazon.com.mx/dp/B0IMPORT2")
  end

  test "does not duplicate an item whose product is already tracked" do
    Product.create!(title: "Ya rastreada", source_url: "https://www.amazon.com.mx/dp/B0IMPORT1")

    assert_difference "Product.count", 2 do
      Wishlists::Import.call(url: "https://www.amazon.com.mx/hz/wishlist/ls/WISHLIST1")
    end
  end

  test "an imported product is rechecked like a hand-added one" do
    Wishlists::Import.call(url: "https://www.amazon.com.mx/hz/wishlist/ls/WISHLIST1")
    product = Product.find_by!(source_url: "https://www.amazon.com.mx/dp/B0IMPORT1")

    assert_difference -> { product.price_observations.count }, 1 do
      Products::FetchJob.perform_now(product.id)
    end

    product.reload
    assert_equal "La silla gamer", product.title
    assert_equal "https://m.media-amazon.com/images/I/example1.jpg", product.image_url
    assert_equal 123_456, product.current_price_cents
    assert product.last_checked_at.present?
    refute product.pending?
  end

  test "raises without creating anything when the list page carries no list" do
    assert_no_difference "Product.count" do
      assert_raises(Wishlists::Import::Failure) do
        Wishlists::Import.call(url: "https://www.amazon.com.mx/hz/wishlist/ls/WISHLISTBLOCKED")
      end
    end
  end

  test "raises without creating anything when a page cannot be read" do
    assert_no_difference "Product.count" do
      assert_raises(Wishlists::Import::Failure) do
        Wishlists::Import.call(url: "https://www.amazon.com.mx/hz/wishlist/ls/WISHLISTFAIL")
      end
    end
  end

  test "stops with what it has when a later page cannot be read" do
    original = Nojx::Client.method(:call)
    fetches = 0

    Nojx::Client.define_singleton_method(:call) do |**kwargs|
      fetches += 1
      fetches == 1 ? original.call(**kwargs) : nil
    end

    begin
      assert_raises(Wishlists::Import::Failure) do
        Wishlists::Import.call(url: "https://www.amazon.com.mx/hz/wishlist/ls/WISHLIST1")
      end
    ensure
      Nojx::Client.define_singleton_method(:call, original)
    end

    assert Product.exists?(source_url: "https://www.amazon.com.mx/dp/B0IMPORT1")
    assert Product.exists?(source_url: "https://www.amazon.com.mx/dp/B0IMPORT3")
    refute Product.exists?(source_url: "https://www.amazon.com.mx/dp/B0IMPORT2")
  end

  test "creates nothing for a valid empty list" do
    assert_no_difference "Product.count" do
      assert_nil Wishlists::Import.call(url: "https://www.amazon.com.mx/hz/wishlist/ls/WISHLISTEMPTY")
    end
  end

  test "a second run adds nothing" do
    url = "https://www.amazon.com.mx/hz/wishlist/ls/WISHLIST1"
    Wishlists::Import.call(url: url)

    assert_no_difference "Product.count" do
      Wishlists::Import.call(url: url)
    end
  end
end
