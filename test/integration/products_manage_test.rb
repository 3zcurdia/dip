require "test_helper"

class ProductsManageTest < ActionDispatch::IntegrationTest
  test "PATCH pause marks paused and redirects see_other" do
    product = products(:pausable_watch)

    patch pause_product_url(product)

    assert_response :see_other
    assert_redirected_to product_url(product)
    assert_equal "paused", product.reload.status
  end

  test "PATCH resume marks active and redirects see_other" do
    product = products(:pausable_watch)
    product.pause!

    patch resume_product_url(product)

    assert_response :see_other
    assert_redirected_to product_url(product)
    assert_equal "active", product.reload.status
  end

  test "GET products list shows paused badge" do
    get products_url

    assert_response :success
    assert_equal "products/index", inertia.component
    rows = inertia.props[:products]
    assert rows.all? { |row| row.key?(:status) }
    assert_equal "paused", rows.find { |row| row[:id] == products(:paused_watch).id }[:status]
    assert_equal "active", rows.find { |row| row[:id] == products(:pausable_watch).id }[:status]
  end

  test "DELETE removes product plus alerts and redirects" do
    product = products(:removable_watch)

    assert_difference "Product.count", -1 do
      assert_difference "PriceObservation.count", -1 do
        assert_difference "Alert.count", -1 do
          delete product_url(product)
        end
      end
    end

    assert_response :see_other
    assert_redirected_to products_url
    refute Product.exists?(product.id)
  end

  test "GET removed product returns 404" do
    product = products(:removable_watch)

    delete product_url(product)
    get product_url(id: product.id)

    assert_response :not_found
  end

  test "PATCH pause unknown id returns 404" do
    statuses = Product.order(:id).pluck(:id, :status)

    patch pause_product_url(id: 0)

    assert_response :not_found
    assert_equal statuses, Product.order(:id).pluck(:id, :status)
  end

  test "DELETE unknown id returns 404" do
    count = Product.count

    delete product_url(id: 0)

    assert_response :not_found
    assert_equal count, Product.count
  end
end
