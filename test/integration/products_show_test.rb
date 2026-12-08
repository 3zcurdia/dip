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

  test "GET /products/:id subscribes the page to the product stream" do
    get product_url(@watch)

    assert_response :success
    assert_select "turbo-cable-stream-source[channel=?]", "Turbo::StreamsChannel", count: 1
  end

  test "GET /products/:id shows current price, change and timestamped values" do
    get product_url(@watch)

    assert_response :success
    assert_select "main p", "$3,299.00"
    assert_select "main span.text-accent", "-$200.00"
    assert_select "#price-history > li:first-child", /\$3,499\.00\s+2026-11-25 09:00:00 UTC/
    assert_select "#price-history > li:last-child", /\$3,299\.00\s+2026-11-25 10:00:00 UTC/
  end

  test "GET /products/:id hands the browser the UTC instants to render in local time" do
    get product_url(@watch)

    assert_response :success
    # Every capture lists a <time> the local_time controller rewrites with the
    # browser's own timezone; the UTC string stays as the no-JS fallback.
    assert_select "#price-history time[data-controller=?]", "local-time", count: 2
    assert_select "#price-history time[datetime=?]", "2026-11-25T09:00:00Z", count: 1
    assert_select "#price-history time[datetime=?]", "2026-11-25T10:00:00Z", count: 1
    assert_select "#price-history time[data-local-time-format-value=?]", "datetime", count: 2
  end

  test "GET /products/:id hands the browser the chart's UTC instants to render in local time" do
    get product_url(@watch)

    assert_response :success
    assert_select "#price-chart svg > text[data-controller=?]", "local-time", count: 4
    assert_select "#price-chart svg > text[data-local-time-format-value=?]", "short", count: 4
    assert_select "#price-chart g title[data-controller=?]", "local-time", count: 2
    assert_select "#price-chart g title[data-local-time-utc-value=?]", "2026-11-25T09:00:00Z", count: 1
    assert_select "#price-chart g title[data-local-time-prefix-value=?]", "$3,499.00", count: 1
  end

  test "GET /products/:id shows failure notice when last scrape failed" do
    @failing.record_failure!(message: "Scrape failed: the product page could not be read.")

    get product_url(@failing)

    assert_response :success
    assert_select "[role=alert]" do
      assert_select "p", "Last check failed"
      assert_select "p", "Scrape failed: the product page could not be read."
      assert_select "p", /Last checked: \d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2} UTC/
      assert_select "p time[data-controller=?]", "local-time", count: 1
    end
    assert_select "main p", "$1,599.00"
  end

  test "GET /products/:id returns 404 for unknown id" do
    get product_url(id: 0)

    assert_response :not_found
  end

  test "GET /products/:id renders the price chart with a dot per reading" do
    get product_url(@watch)

    assert_response :success
    assert_select "#price-chart svg[role=img]"
    assert_select "#price-chart polyline", 1
    assert_equal [ "$3,499.00 — 2026-11-25 09:00:00 UTC", "$3,299.00 — 2026-11-25 10:00:00 UTC" ],
      css_select("#price-chart g title").map(&:text)

    svg = css_select("#price-chart svg").first
    assert_match(/Price over time from \$3,499\.00 at 2026-11-25 09:00:00 UTC to \$3,299\.00 at 2026-11-25 10:00:00 UTC\./,
      svg["aria-label"])
    assert_no_match(/Target price/, svg["aria-label"])
    # No target on this product, so no target line.
    assert_select "#price-chart line[stroke-dasharray]", 0
    # Money labels on the y axis.
    assert_select "#price-chart text", /\$3,400\.00/
  end

  test "GET /products/:id draws the target line for a product with a target" do
    target = Product.find_by!(source_url: "https://www.amazon.com.mx/dp/B0TARGET01")

    get product_url(target)

    assert_response :success
    assert_select "#price-chart line[stroke-dasharray=?]", "6 4"
    assert_select "#price-chart text", "Target $3,000.00"

    svg = css_select("#price-chart svg").first
    assert_match(/Target price \$3,000\.00\./, svg["aria-label"])
  end

  test "GET /products/:id draws the target line from an alert after the target was cleared" do
    target = Product.find_by!(source_url: "https://www.amazon.com.mx/dp/B0TARGET01")
    target.update!(target_price_cents: nil)

    get product_url(target)

    assert_response :success
    assert_select "#price-chart line[stroke-dasharray=?]", "6 4"
    assert_select "#price-chart text", "Target $3,000.00"
  end

  test "GET /products/:id marks readings at or below the target" do
    target = Product.find_by!(source_url: "https://www.amazon.com.mx/dp/B0TARGET01")
    target.price_observations.create!(price_cents: 280_000, currency: "MXN", observed_at: Time.utc(2026, 11, 25, 11))

    get product_url(target)

    assert_response :success
    assert_select "#price-chart circle.stroke-danger", 1
  end

  test "GET /products/:id shows the chart without a target line when no target is set" do
    product = Product.find_by!(source_url: "https://www.amazon.com.mx/dp/B0NOTARGET1")

    get product_url(product)

    assert_response :success
    assert_select "#price-chart svg[role=img]"
    assert_select "#price-chart line[stroke-dasharray]", 0
  end

  test "GET /products/:id omits the chart while there are no readings" do
    product = Product.create!(title: "Sin lecturas", source_url: "https://www.amazon.com.mx/dp/B0EMPTY01")

    get product_url(product)

    assert_response :success
    assert_select "#price-chart", 0
    assert_select "#price-history", 0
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

  test "GET /products/:id shows one page of 20 readings with a nav while the chart keeps every reading" do
    25.times do |i|
      @watch.price_observations.create!(price_cents: 300_000 + i, observed_at: Time.utc(2026, 11, 26) + i.hours)
    end

    get product_url(@watch)

    assert_response :success
    assert_select "#price-history > li", 20
    assert_select "nav.pagy[aria-label=?]", "Pages"
    assert_select "nav.pagy a[href=?]", product_path(@watch, page: 2)
    assert_select "#price-chart circle.fill-accent", 27

    get product_url(@watch, page: 2)

    assert_response :success
    assert_select "#price-history > li", 7
    assert_select "#price-chart circle.fill-accent", 27
  end
end
