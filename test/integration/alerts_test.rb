require "test_helper"

class AlertsTest < ActionDispatch::IntegrationTest
  setup do
    @target = Product.find_by!(source_url: "https://www.amazon.com.mx/dp/B0TARGET01")
  end

  test "GET /alerts lists the alerts newest first with their product" do
    get alerts_url

    assert_response :success
    assert_select "h1", "Alerts"
    assert_select "#alerts > li", 3

    assert_select "#alerts > li:first-child" do
      assert_select "a[href=?]", product_path(products(:removable_watch)), "Consola para remover"
      assert_select "p", /Reached the target: \$4,799\.00 \(target \$5,000\.00\)/
    end

    assert_select "#alerts li a[href=?]", product_path(@target), text: "Pantalla de oferta"
    assert_select "#alerts li p", /Reached the target: \$2,799\.00 \(target \$3,000\.00\)/
  end

  test "GET /alerts hands the browser the UTC instants to render in local time" do
    get alerts_url

    assert_response :success
    assert_select "#alerts > li time[data-controller=?]", "local-time", count: 3
    assert_select "#alerts > li time[datetime=?]", "2026-11-25T10:05:00Z", count: 2
    assert_select "#alerts > li time[datetime=?]", "2026-11-25T09:05:00Z", count: 1
  end

  test "GET /alerts marks viewed alerts read and clears the badge" do
    assert_equal 2, Alert.unread.count

    get alerts_url

    assert_response :success
    assert_equal 0, Alert.unread.count
    assert Alert.all.all? { |alert| alert.read_at.present? }
    assert_select "#unread-alerts-badge", 0
  end

  test "other pages show the unread badge" do
    get products_url

    assert_select "#unread-alerts-badge", "2"
  end

  test "GET /alerts shows empty state when no alerts exist" do
    Alert.delete_all

    get alerts_url

    assert_response :success
    assert_select "#alerts", 0
    assert_select "main p", /No alerts yet/
  end

  test "GET /products/:id shows target and hit notice" do
    get product_url(@target)

    assert_response :success
    assert_select "main", /Dip alerts you when the price reaches \$3,000\.00/
    assert_select ".badge", "Target reached"
  end
end
