require "test_helper"

class ImportsTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  test "GET /import/new renders the wish list form nested under import" do
    get new_imports_url

    assert_response :success
    assert_select "h1", "Import a wish list"
    assert_select "form#import_wish_list[action=?][method=post]", imports_path do
      assert_select "input[name=?]", "import[source_url]"
    end
  end

  test "POST /import enqueues the wish list job with the normalized URL and redirects" do
    assert_enqueued_with(
      job: Wishlists::ImportJob,
      args: [ "https://www.amazon.com.mx/hz/wishlist/ls/IMPORTTEST1" ]
    ) do
      post imports_url, params: { import: { source_url: "https://www.amazon.com.mx/hz/wishlist/ls/IMPORTTEST1?share=1" } }
    end

    assert_response :see_other
    assert_redirected_to products_url
    follow_redirect!
    assert_select "[role=status]", /Importing the wish list/
  end

  test "POST /import with a URL that is not a list re-renders the form and enqueues nothing" do
    assert_no_enqueued_jobs do
      post imports_url, params: { import: { source_url: "https://www.amazon.com.mx/dp/B0EXAMPLE1" } }
    end

    assert_response :unprocessable_content
    assert_select "#wish-list-url[value=?]", "https://www.amazon.com.mx/dp/B0EXAMPLE1"
    assert_select "#wish-list-url-error", /amazon\.com\.mx wish list/
  end

  test "POST /import without the import key answers 400" do
    post imports_url, params: { source_url: "https://www.amazon.com.mx/hz/wishlist/ls/FLAT1" }

    assert_response :bad_request
  end
end
