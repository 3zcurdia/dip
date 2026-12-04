require "test_helper"

class Wishlists::ImportJobTest < ActiveSupport::TestCase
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

  test "runs the import for the given url" do
    assert_difference "Product.count", 3 do
      Wishlists::ImportJob.perform_now("https://www.amazon.com.mx/hz/wishlist/ls/WISHLIST1")
    end
  end

  test "a second run adds nothing" do
    url = "https://www.amazon.com.mx/hz/wishlist/ls/WISHLIST1"
    Wishlists::ImportJob.perform_now(url)

    assert_no_difference "Product.count" do
      Wishlists::ImportJob.perform_now(url)
    end
  end

  test "propagates a failure without creating products" do
    assert_no_difference "Product.count" do
      assert_raises(Wishlists::Import::Failure) do
        Wishlists::ImportJob.perform_now("https://www.amazon.com.mx/hz/wishlist/ls/WISHLISTBLOCKED")
      end
    end
  end
end
