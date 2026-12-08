require "test_helper"

class ProductsTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  test "GET / renders the tracked products list" do
    get root_url

    assert_response :success
    assert_select "h1", "Tracked products"
  end

  test "GET /products subscribes the list to the products stream" do
    get products_url

    assert_response :success
    assert_select "turbo-cable-stream-source[channel=?]", "Turbo::StreamsChannel", count: 1
  end

  test "GET /products lists every product with a link to its page" do
    get products_url

    assert_response :success
    assert_select "#products > li", Product.count
    Product.find_each do |product|
      assert_select "##{dom_id(product)} a[href=?]", product_path(product)
    end
  end

  test "GET /products shows one page of 20 products with a nav to the next page" do
    15.times do |i|
      Product.create!(title: "Extra #{i}", source_url: "https://www.amazon.com.mx/dp/B0PAGE#{i}")
    end

    get products_url

    assert_response :success
    assert_select "#products > li", 20
    assert_select "nav.pagy[aria-label=?]", "Pages"
    assert_select "nav.pagy a[href=?]", products_path(page: 2)

    get products_url(page: 2)

    assert_response :success
    assert_select "#products > li", 5
  end

  test "GET /products links to the add and import pages" do
    get products_url

    assert_select "main a[href=?]", new_product_path, text: "Add product"
    assert_select "main a[href=?]", new_imports_path, text: "Import wish list"
    assert_select "form#new_product", 0
  end

  test "GET /products/new renders the add form nested under product" do
    get new_product_url

    assert_response :success
    assert_select "h1", "Add a product"
    assert_select "form#new_product[action=?][method=post]", products_path do
      assert_select "input[name=?]", "product[url]"
      assert_select "input[name=?]", "product[target_text]"
    end
  end

  test "GET /products shows the price and change since the first reading" do
    get products_url

    assert_response :success
    assert_select "##{dom_id(products(:checkable_watch))}" do
      assert_select "p", "$3,299.00"
      assert_select "span.text-accent", "-$200.00"
    end
    assert_select "##{dom_id(products(:added_product))}" do
      assert_select "p", "$2,499.00"
      assert_select "span", "$0.00"
    end
  end

  test "POST /products with valid URL saves the product and enqueues its first read" do
    assert_difference "Product.count", 1 do
      assert_no_difference "PriceObservation.count" do
        assert_enqueued_with(job: Products::FetchJob) do
          post products_url, params: { product: { url: "https://www.amazon.com.mx/Silla/dp/B0POST01?tag=aff" } }
        end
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
    assert_select "h1", "Add a product"
    assert_select "#product-url[aria-invalid=true]"
    assert_select "#product-url[value=?]", "https://example.com/dp/B0POST02"
    assert_select "#product-url-error", /amazon\.com\.mx product page/
  end

  test "POST /products with duplicate URL renders errors unprocessable_content" do
    assert_no_difference "Product.count" do
      post products_url, params: { product: { url: "https://www.amazon.com.mx/Otra/dp/B0DUPE01?ref=dup" } }
    end

    assert_response :unprocessable_content
    assert_select "#product-url-error", /already/
  end

  test "POST /products without the product key answers 400" do
    post products_url, params: { url: "https://www.amazon.com.mx/dp/B0FLAT01" }

    assert_response :bad_request
  end

  # The URL validates, so the product is saved and the read is deferred to
  # Products::FetchJob, which records the failure (see
  # test/jobs/products/fetch_job_test.rb). Nothing is scraped in the request.
  test "POST /products with a URL that cannot be read still saves and enqueues the read" do
    assert_difference "Product.count", 1 do
      assert_enqueued_with(job: Products::FetchJob) do
        post products_url, params: { product: { url: "https://www.amazon.com.mx/dp/B0FAIL" } }
      end
    end

    assert_response :see_other
    assert_redirected_to products_url
  end

  test "GET /products marks a just-added product pending until its first read" do
    post products_url, params: { product: { url: "https://www.amazon.com.mx/dp/B0PEND01" } }
    product = Product.find_by!(source_url: "https://www.amazon.com.mx/dp/B0PEND01")

    get products_url

    assert_select "##{dom_id(product)}" do
      assert_select "a", "B0PEND01"
      assert_select "p", "Reading first price…"
    end
  end

  test "POST /products with valid target saves and shows target" do
    post products_url, params: { product: { url: "https://www.amazon.com.mx/dp/B0INTTGT01", target_text: "3000.00" } }

    assert_response :see_other
    product = Product.find_by!(source_url: "https://www.amazon.com.mx/dp/B0INTTGT01")
    assert_equal 300_000, product.target_price_cents
    assert_equal "MXN", product.target_currency

    follow_redirect!

    assert_select "[role=status]", /Product added/
    assert_select "##{dom_id(product)}" do
      assert_select "span", "Target: $3,000.00"
      assert_select ".badge", text: "Target reached", count: 0
    end
  end

  test "POST /products with invalid target renders errors unprocessable_content" do
    assert_no_difference "Product.count" do
      post products_url, params: { product: { url: "https://www.amazon.com.mx/dp/B0INTTGT02", target_text: "0" } }
    end

    assert_response :unprocessable_content
    assert_select "#product-target-error", /positive price/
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

  test "PATCH /products/:id with an invalid target re-renders the edit form" do
    product = Product.find_by!(source_url: "https://www.amazon.com.mx/dp/B0TARGET01")

    patch product_url(product), params: { product: { target_text: "nope" } }

    assert_response :unprocessable_content
    assert_select "#product-target[value=nope]"
    assert_select "#product-target-error", /positive price/
    assert_equal 300_000, product.reload.target_price_cents
  end

  test "GET / sorts by price change ascending by default" do
    drop = product_with_readings("B0LIST01", 400_000, 300_000)
    flat = product_with_readings("B0LIST02", 150_000)
    hike = product_with_readings("B0LIST03", 100_000, 200_000)

    get products_url

    ids = css_select("#products > li").map { |li| li["id"] }
    assert ids.index(dom_id(drop)) < ids.index(dom_id(flat))
    assert ids.index(dom_id(flat)) < ids.index(dom_id(hike))
  end

  test "GET / with sort=change&dir=desc orders by price change descending" do
    drop = product_with_readings("B0LIST04", 400_000, 300_000)
    hike = product_with_readings("B0LIST05", 100_000, 200_000)

    get products_url(sort: "change", dir: "desc")

    ids = css_select("#products > li").map { |li| li["id"] }
    assert ids.index(dom_id(hike)) < ids.index(dom_id(drop))
  end

  test "GET / with sort=price orders by current price ascending" do
    cheap = product_with_readings("B0LIST06", 99_900)
    pricey = product_with_readings("B0LIST07", 999_900)

    get products_url(sort: "price", dir: "asc")

    ids = css_select("#products > li").map { |li| li["id"] }
    assert ids.index(dom_id(cheap)) < ids.index(dom_id(pricey))
  end

  test "GET / with sort=title orders alphabetically" do
    b = product_with_readings("B0LIST08", 100_000, title: "Bocina")
    a = product_with_readings("B0LIST09", 100_000, title: "abanico")

    get products_url(sort: "title", dir: "asc")

    ids = css_select("#products > li").map { |li| li["id"] }
    assert ids.index(dom_id(a)) < ids.index(dom_id(b))
  end

  test "GET / active sort link toggles direction" do
    get products_url

    assert_select "a.sort-link[href=?]", products_path(sort: "change", dir: "desc"), text: /Price change/
    assert_select "a.sort-link[href=?]", products_path(sort: "price", dir: "asc"), text: /Current price/
  end

  test "GET / sort links carry the sort into the page nav" do
    15.times do |i|
      Product.create!(title: "Extra #{i}", source_url: "https://www.amazon.com.mx/dp/B0SORTPAGE#{i}")
    end

    get products_url(sort: "change", dir: "asc")

    assert_select "nav.pagy a[href*='page=2'][href*='sort=change'][href*='dir=asc']"
  end

  private

  def product_with_readings(code, *prices, title: "B0SORT")
    product = Product.create!(title: title, source_url: "https://www.amazon.com.mx/dp/#{code}")
    prices.each_with_index do |cents, i|
      product.price_observations.create!(price_cents: cents, currency: "MXN", observed_at: Time.utc(2026, 12, 1, 10 + i))
    end
    product
  end
end
