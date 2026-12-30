# Fake HTTP transport used only by tests: answers a Nojx::Client POST with
# canned JSON or raises Nojx::Client::Error, keyed off the URL so each test
# picks its scenario by ASIN marker. FAKE_NOJX_PRICE overrides the default
# product price so a test can change the price between two checks of the same
# product. The payloads mirror what nojx returns for the selector specs in
# config/nojx/.
class FakeNojxTransport
  DEFAULT_PRICE = "$1,234.56"

  attr_reader :requests

  # A callable run once, in the middle of the next scrape, so a test can
  # change the world while Prices::Recheck is waiting on the service.
  attr_writer :during_next_post

  def initialize
    @requests = []
  end

  def post(endpoint, url:, selectors:)
    @requests << { endpoint: endpoint, url: url, selectors: selectors }
    hook, @during_next_post = @during_next_post, nil
    hook&.call

    case url
    when /B0FAIL/
      raise Nojx::Client::Error, "unable to load the product page"
    when /B0NOTJSON/
      raise Nojx::Client::Error, "nojx returned non-JSON output"
    when /B0CAPTCHA/
      { "title" => "Robot Check", "price" => nil, "image" => nil }
    when /B0BADPRICE/
      { "title" => "Cafetera espresso", "price" => "no disponible", "image" => "https://m.media-amazon.com/images/I/badprice01.jpg" }
    when /WISHLIST2/
      {
        "list_title" => nil,
        "items" => [
          { "title" => "Item de la pagina dos", "url" => "/dp/B0IMPORT2/?coliid=I2", "image" => nil, "price" => "$50.00" }
        ],
        "next_page" => nil
      }
    when /WISHLIST1/
      {
        "list_title" => "Lista de prueba",
        "items" => [
          { "title" => "Item con precio", "url" => "/dp/B0IMPORT1/?coliid=I1", "image" => "https://m.media-amazon.com/images/I/import1.jpg", "price" => "$1,234.56" },
          { "title" => "Item sin precio", "url" => "/dp/B0IMPORT3/?coliid=I3", "image" => nil, "price" => nil }
        ],
        "next_page" => "/hz/wishlist/slv/items?paginationToken=WISHLIST2"
      }
    when /WISHLISTEMPTY/
      { "list_title" => "Lista vacia", "items" => [], "next_page" => nil }
    when /WISHLISTBLOCKED/
      { "list_title" => nil, "items" => [], "next_page" => nil }
    when /WISHLISTFAIL/
      raise Nojx::Client::Error, "unable to load the wish list"
    else
      {
        "title" => "La silla gamer",
        "price" => ENV.fetch("FAKE_NOJX_PRICE", DEFAULT_PRICE),
        "image" => "https://m.media-amazon.com/images/I/example1.jpg"
      }
    end
  end
end
