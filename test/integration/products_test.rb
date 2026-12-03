require "test_helper"

class ProductsTest < ActionDispatch::IntegrationTest
  setup do
    Nojx::Client.default_bin = Rails.root.join("test/support/bin/fake_nojx").to_s
  end

  teardown do
    Nojx::Client.default_bin = nil
  end

  test "GET /products renders products/index with products prop" do
    get products_url

    assert_response :success
    assert_equal "products/index", inertia.component
    assert_kind_of Array, inertia.props[:products]
    assert_equal Product.count, inertia.props[:products].size
  end

  test "GET /products shows zero change for single observation products" do
    get products_url

    assert_response :success
    inertia.props[:products].each do |product|
      if product[:title] == "Cafetera espresso"
        assert_equal 2, product[:observations_count]
        assert_equal(-20_000, product[:change_cents])
      else
        assert_equal 0, product[:change_cents]
        assert_equal 1, product[:observations_count]
      end
    end

    added = inertia.props[:products].find { |product| product[:title] == "La silla gamer" }
    assert_equal 249_900, added[:price_cents]
    assert_equal "MXN", added[:currency]
  end

  test "POST /products with valid URL creates and redirects see_other" do
    assert_difference "Product.count", 1 do
      assert_difference "PriceObservation.count", 1 do
        post products_url, params: { product: { url: "https://www.amazon.com.mx/Silla/dp/B0POST01?tag=aff" } }
      end
    end

    assert_response :see_other
    assert_redirected_to products_url
    assert_equal "https://www.amazon.com.mx/dp/B0POST01", Product.order(:id).last.source_url
  end

  test "POST /products with bad URL renders errors unprocessable_content" do
    assert_no_difference "Product.count" do
      post products_url, params: { product: { url: "https://example.com/dp/B0POST02" } }
    end

    assert_response :unprocessable_content
    assert_equal "products/index", inertia.component
    assert_match(/amazon\.com\.mx product page/, inertia.props[:errors][:source_url].join(" "))
  end

  test "POST /products with duplicate URL renders errors unprocessable_content" do
    assert_no_difference "Product.count" do
      post products_url, params: { product: { url: "https://www.amazon.com.mx/Otra/dp/B0DUPE01?ref=dup" } }
    end

    assert_response :unprocessable_content
    assert_match(/already/, inertia.props[:errors][:source_url].join(" "))
  end

  test "POST /products with failed scrape saves nothing and renders errors" do
    assert_no_difference [ "Product.count", "PriceObservation.count" ] do
      post products_url, params: { product: { url: "https://www.amazon.com.mx/dp/B0FAIL" } }
    end

    assert_response :unprocessable_content
    assert_match(/scrape/i, inertia.props[:errors][:base].join(" "))
  end

  test "POST /products with valid target saves and shows target" do
    post products_url, params: { product: { url: "https://www.amazon.com.mx/dp/B0INTTGT01", target_text: "3000.00" } }

    assert_response :see_other
    product = Product.find_by!(source_url: "https://www.amazon.com.mx/dp/B0INTTGT01")
    assert_equal 300_000, product.target_price_cents
    assert_equal "MXN", product.target_currency

    get products_url

    row = inertia.props[:products].find { |item| item[:id] == product.id }
    assert_equal 300_000, row[:target_price_cents]
    assert_equal "MXN", row[:target_currency]
    assert_equal false, row[:has_unread_alert]
  end

  test "POST /products with invalid target renders errors unprocessable_content" do
    assert_no_difference "Product.count" do
      post products_url, params: { product: { url: "https://www.amazon.com.mx/dp/B0INTTGT02", target_text: "0" } }
    end

    assert_response :unprocessable_content
    assert_equal "products/index", inertia.component
    assert_match(/positive price/, inertia.props[:errors][:target_text].join(" "))
  end

  test "PATCH /products/:id changes the target and retargets future checks" do
    product = Product.find_by!(source_url: "https://www.amazon.com.mx/dp/B0TARGET01")

    patch product_url(product), params: { product: { target_text: "2500.00" } }

    assert_response :see_other
    assert_redirected_to product_url(product)

    product.reload
    assert_equal 250_000, product.target_price_cents
    assert product.target_hit_by?(250_000)
    assert product.target_hit_by?(249_900)
    refute product.target_hit_by?(250_100)
  end

  test "PATCH /products/:id with blank target clears the target" do
    product = Product.find_by!(source_url: "https://www.amazon.com.mx/dp/B0TARGET01")

    patch product_url(product), params: { product: { target_text: "" } }

    assert_response :see_other
    assert_nil product.reload.target_price_cents
    refute product.target_hit_by?(100)
  end
end
