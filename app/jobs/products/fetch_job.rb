class Products::FetchJob < ApplicationJob
  # Contract: reads a freshly created product's page once through
  # Prices::Recheck, which replaces the placeholder title and image, appends
  # the first PriceObservation and records the check — or records the failure
  # and leaves the product for the hourly sweep to retry. Returns void. A
  # missing selector spec file (Errno::ENOENT) propagates as a programmer
  # error; scrape failures never raise, they are recorded by the service.
  def perform(product)
    Prices::Recheck.call(product: product)
  end
end
