require "test_helper"

class ProductsShowTest < ActionDispatch::IntegrationTest
  setup do
    @watch = Product.find_by!(source_url: "https://www.amazon.com.mx/dp/B0WATCH01")
    @failing = Product.find_by!(source_url: "https://www.amazon.com.mx/dp/B0FAIL01")
  end

  test "GET /products/:id renders the product with its price history" do
    get product_url(@watch)

    assert_response :success
    assert_select "h1", "Cafetera espresso"
    assert_select "#price-history > li", 2
  end

  test "GET /products/:id shows current price, change and timestamped values" do
    get product_url(@watch)

    assert_response :success
    assert_select "main p", "$3,299.00"
    assert_select "main span.text-accent", "-$200.00"
    assert_select "#price-history > li:first-child", /\$3,499\.00\s+2026-11-25 09:00:00 UTC/
    assert_select "#price-history > li:last-child", /\$3,299\.00\s+2026-11-25 10:00:00 UTC/
  end

  test "GET /products/:id shows failure notice when last scrape failed" do
    @failing.record_failure!(message: "Scrape failed: the product page could not be read.")

    get product_url(@failing)

    assert_response :success
    assert_select "[role=alert]" do
      assert_select "p", "Last check failed"
      assert_select "p", "Scrape failed: the product page could not be read."
      assert_select "p", /Last checked: \d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2} UTC/
    end
    assert_select "main p", "$1,599.00"
  end

  test "GET /products/:id returns 404 for unknown id" do
    get product_url(id: 0)

    assert_response :not_found
  end

  test "GET /products/:id/edit renders the target form" do
    product = Product.find_by!(source_url: "https://www.amazon.com.mx/dp/B0TARGET01")

    get edit_product_url(product)

    assert_response :success
    assert_select "form[action=?]", product_path(product) do
      assert_select "input[name=_method][value=patch]", 1
      assert_select "input[name=?][value=?]", "product[target_text]", "3000.00"
    end
  end
end
