require "test_helper"

class Nojx::ClientTest < ActiveSupport::TestCase
  SPEC_PATH = Rails.root.join("config/nojx/amazon_mx_product.json").to_s
  WISHLIST_SPEC_PATH = Rails.root.join("config/nojx/amazon_mx_wishlist.json").to_s

  setup do
    @transport = FakeNojxTransport.new
    Nojx::Client.transport = @transport
    Nojx::Client.base_url = "http://nojx.test:3000"
  end

  teardown do
    Nojx::Client.transport = nil
    Nojx::Client.base_url = nil
  end

  test "returns parsed hash for a successful scrape" do
    result = Nojx::Client.call(url: "https://www.amazon.com.mx/dp/B0GOOD", spec_path: SPEC_PATH)

    assert_equal "La silla gamer", result["title"]
    assert_equal "$1,234.56", result["price"]
    assert result["image"].present?
  end

  test "posts the url and the parsed selector spec to the service" do
    Nojx::Client.call(url: "https://www.amazon.com.mx/dp/B0GOOD", spec_path: SPEC_PATH)

    request = @transport.requests.sole
    assert_equal "http://nojx.test:3000/scrape", request[:endpoint]
    assert_equal "https://www.amazon.com.mx/dp/B0GOOD", request[:url]
    assert_equal JSON.parse(File.read(SPEC_PATH)), request[:selectors]
  end

  test "returns nil when the service cannot answer" do
    result = Nojx::Client.call(url: "https://www.amazon.com.mx/dp/B0FAIL", spec_path: SPEC_PATH)

    assert_nil result
  end

  test "returns nil when the service answers non-JSON" do
    result = Nojx::Client.call(url: "https://www.amazon.com.mx/dp/B0NOTJSON", spec_path: SPEC_PATH)

    assert_nil result
  end

  test "raises when the selector spec file is missing" do
    assert_raises(Errno::ENOENT) do
      Nojx::Client.call(url: "https://www.amazon.com.mx/dp/B0GOOD", spec_path: "/missing/spec.json")
    end
  end

  test "returns the parsed hash when the scrape has no price key" do
    result = Nojx::Client.call(
      url: "https://www.amazon.com.mx/hz/wishlist/ls/WISHLIST1",
      spec_path: WISHLIST_SPEC_PATH
    )

    refute result.key?("price")
    assert_equal "Lista de prueba", result["list_title"]
  end

  test "returns the wish list payload with items and next_page" do
    result = Nojx::Client.call(
      url: "https://www.amazon.com.mx/hz/wishlist/ls/WISHLIST1",
      spec_path: WISHLIST_SPEC_PATH
    )

    assert_equal "Lista de prueba", result["list_title"]
    assert_equal 2, result["items"].size
    assert_equal "/hz/wishlist/slv/items?paginationToken=WISHLIST2", result["next_page"]
  end
end
