require "test_helper"

class AlertsTest < ActionDispatch::IntegrationTest
  setup do
    @target = Product.find_by!(source_url: "https://www.amazon.com.mx/dp/B0TARGET01")
  end

  test "GET /alerts renders alerts/index with alerts prop" do
    get alerts_url

    assert_response :success
    assert_equal "alerts/index", inertia.component

    alerts = inertia.props[:alerts]
    assert_kind_of Array, alerts
    assert_equal 3, alerts.size

    newest = alerts.first
    assert_equal 479_900, newest[:price_cents]
    assert_equal "MXN", newest[:currency]
    assert_equal 500_000, newest[:target_cents]
    assert_equal products(:removable_watch).id, newest[:product][:id]
    assert_equal "Consola para remover", newest[:product][:title]
    assert newest[:created_at].present?

    newest_target = alerts.find { |alert| alert[:product][:id] == @target.id }
    assert_equal 279_900, newest_target[:price_cents]
    assert_equal "MXN", newest_target[:currency]
    assert_equal 300_000, newest_target[:target_cents]
    assert_equal "Pantalla de oferta", newest_target[:product][:title]
    assert newest_target[:created_at].present?
  end

  test "GET /alerts marks viewed alerts read and clears the badge" do
    assert_equal 2, Alert.unread.count

    get alerts_url

    assert_response :success
    assert_equal 0, Alert.unread.count
    assert_equal 0, inertia.props[:unread_alerts_count]
    assert inertia.props[:alerts].all? { |alert| alert[:read_at].present? }
  end

  test "GET /alerts shows empty state when no alerts exist" do
    Alert.delete_all

    get alerts_url

    assert_response :success
    assert_equal "alerts/index", inertia.component
    assert_equal [], inertia.props[:alerts]
    assert_equal 0, inertia.props[:unread_alerts_count]
  end

  test "GET /products/:id shows target and hit notice" do
    get product_url(@target)

    assert_response :success
    product = inertia.props[:product]
    assert_equal 300_000, product[:target_price_cents]
    assert_equal "MXN", product[:target_currency]
    assert_equal true, product[:has_unread_alert]
  end
end
