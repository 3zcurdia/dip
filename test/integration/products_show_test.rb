require "test_helper"

class ProductsShowTest < ActionDispatch::IntegrationTest
  setup do
    @watch = Product.find_by!(source_url: "https://www.amazon.com.mx/dp/B0WATCH01")
    @failing = Product.find_by!(source_url: "https://www.amazon.com.mx/dp/B0FAIL01")
  end

  test "GET /products/:id renders products/show with observations prop" do
    get product_url(@watch)

    assert_response :success
    assert_equal "products/show", inertia.component
    assert_equal @watch.id, inertia.props[:product][:id]
    assert_equal "Cafetera espresso", inertia.props[:product][:title]
    assert_kind_of Array, inertia.props[:observations]
    assert_equal 2, inertia.props[:observations].size
  end

  test "GET /products/:id shows current price plus timestamped values" do
    get product_url(@watch)

    assert_response :success
    product = inertia.props[:product]
    assert_equal 329_900, product[:price_cents]
    assert_equal "MXN", product[:currency]
    assert_equal(-20_000, product[:change_cents])
    assert_equal 2, product[:observations_count]

    observations = inertia.props[:observations]
    assert_equal [ 349_900, 329_900 ], observations.map { |o| o[:price_cents] }
    assert observations.all? { |o| o[:currency] == "MXN" && o[:observed_at].present? }
    assert_match(/2026-11-25T09:00/, observations.first[:observed_at].to_s)
    assert_match(/2026-11-25T10:00/, observations.last[:observed_at].to_s)
  end

  test "GET /products/:id shows failure notice when last scrape failed" do
    @failing.record_failure!(message: "Scrape failed: the product page could not be read.")

    get product_url(@failing)

    assert_response :success
    product = inertia.props[:product]
    assert_equal "Scrape failed: the product page could not be read.", product[:last_scrape_error]
    assert product[:last_scrape_failed_at].present?
    assert product[:last_checked_at].present?
    assert_equal 159_900, product[:price_cents]
  end

  test "GET /products/:id returns 404 for unknown id" do
    get product_url(id: 0)

    assert_response :not_found
  end
end
