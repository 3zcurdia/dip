require "test_helper"

class AlertTest < ActiveSupport::TestCase
  setup do
    @product = Product.create!(title: "Pantalla de oferta", source_url: "https://www.amazon.com.mx/dp/B0ALERT01")
  end

  test "unread scope returns only unread alerts" do
    unread = @product.alerts.create!(price_cents: 279_900, currency: "MXN", target_cents: 300_000)
    read = @product.alerts.create!(price_cents: 289_900, currency: "MXN", target_cents: 300_000, read_at: Time.current.utc)

    assert_kind_of ActiveRecord::Relation, Alert.unread
    assert_includes Alert.unread, unread
    refute_includes Alert.unread, read
  end

  test "ordered scope sorts newest first" do
    older = @product.alerts.create!(price_cents: 279_900, currency: "MXN", target_cents: 300_000, created_at: 1.day.ago)
    newer = @product.alerts.create!(price_cents: 289_900, currency: "MXN", target_cents: 300_000, created_at: 1.hour.ago)

    assert_kind_of ActiveRecord::Relation, Alert.ordered
    assert_equal [ newer, older ], Alert.ordered.where(product: @product).to_a
  end

  test "mark_viewed! marks given ids read and counts them" do
    unread = @product.alerts.create!(price_cents: 279_900, currency: "MXN", target_cents: 300_000)
    other = @product.alerts.create!(price_cents: 289_900, currency: "MXN", target_cents: 300_000)

    assert_equal 2, Alert.mark_viewed!([ unread.id, other.id ])
    assert_equal 0, Alert.unread.where(product: @product).count
    assert unread.reload.read_at.present?
    assert other.reload.read_at.present?

    assert_equal 0, Alert.mark_viewed!([ unread.id ])
    assert_equal 0, Alert.mark_viewed!([])
  end
end
