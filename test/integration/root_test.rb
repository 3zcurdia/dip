require "test_helper"

class RootTest < ActionDispatch::IntegrationTest
  test "GET / renders the Home Inertia component" do
    get root_url

    assert_response :success
    assert_equal "home/index", inertia.component
  end

  test "GET / passes the app_name prop" do
    get root_url

    assert_response :success
    assert_equal "Dip", inertia.props[:app_name]
  end
end
