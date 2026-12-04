require "test_helper"

class Nojx::ClientTest < ActiveSupport::TestCase
  FAKE_BIN = Rails.root.join("test/support/bin/fake_nojx").to_s
  SPEC_PATH = Rails.root.join("config/nojx/amazon_mx_product.json").to_s
  WISHLIST_SPEC_PATH = Rails.root.join("config/nojx/amazon_mx_wishlist.json").to_s

  test "returns parsed hash for a successful scrape" do
    result = Nojx::Client.call(url: "https://www.amazon.com.mx/dp/B0GOOD", spec_path: SPEC_PATH, bin: FAKE_BIN)

    assert_equal "La silla gamer", result["title"]
    assert_equal "$1,234.56", result["price"]
    assert result["image"].present?
  end

  test "returns nil when the binary exits non-zero" do
    result = Nojx::Client.call(url: "https://www.amazon.com.mx/dp/B0FAIL", spec_path: SPEC_PATH, bin: FAKE_BIN)

    assert_nil result
  end

  test "returns nil when stdout is not JSON" do
    result = Nojx::Client.call(url: "https://www.amazon.com.mx/dp/B0NOTJSON", spec_path: SPEC_PATH, bin: FAKE_BIN)

    assert_nil result
  end

  test "returns the parsed hash when the scrape has no price key" do
    result = Nojx::Client.call(
      url: "https://www.amazon.com.mx/hz/wishlist/ls/WISHLIST1",
      spec_path: WISHLIST_SPEC_PATH,
      bin: FAKE_BIN
    )

    refute result.key?("price")
    assert_equal "Lista de prueba", result["list_title"]
  end

  test "returns the wish list payload with items and next_page" do
    result = Nojx::Client.call(
      url: "https://www.amazon.com.mx/hz/wishlist/ls/WISHLIST1",
      spec_path: WISHLIST_SPEC_PATH,
      bin: FAKE_BIN
    )

    assert_equal "Lista de prueba", result["list_title"]
    assert_equal 2, result["items"].size
    assert_equal "/hz/wishlist/slv/items?paginationToken=WISHLIST2", result["next_page"]
  end
end
