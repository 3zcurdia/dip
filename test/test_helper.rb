ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"

module ActiveSupport
  class TestCase
    # Run tests in parallel with specified workers
    parallelize(workers: :number_of_processors)

    # Setup all fixtures in test/fixtures/*.yml for all tests in alphabetical order.
    fixtures :all

    # Add more helper methods to be used by all tests here...

    # Runs the block with the fake nojx serving `price` as the product price
    # instead of its default one, so a test can move a product's price
    # between two checks of the same product. Restores the default price
    # afterwards even when the block raises.
    def with_fake_price(price)
      ENV["FAKE_NOJX_PRICE"] = price
      yield
    ensure
      ENV.delete("FAKE_NOJX_PRICE")
    end
  end
end
