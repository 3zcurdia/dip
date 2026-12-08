class Prices::CheckJob < ApplicationJob
  # Seconds between consecutive scrapes in one sweep; pacing keeps the
  # scraper from hammering amazon.com.mx. Zero disables the pause (tests).
  SLEEP_BETWEEN_SCRAPES = 5

  # Contract: one sweep over Product.checkable in id order. Each product
  # gets at most one recorded reading — a new observation, or its latest
  # same-price observation moved forward — or one failure marker per sweep;
  # a product that fails is recorded and the sweep continues to the next one;
  # scrapes are paced by SLEEP_BETWEEN_SCRAPES except after the last product.
  # Returns void. A missing selector spec file (Errno::ENOENT) propagates as
  # a programmer error; every other StandardError becomes that product's
  # failure marker and the sweep continues. A recorded failure from the
  # rescue also broadcasts that product's updated card and show page.
  def perform
    products = Product.checkable.to_a

    products.each_with_index do |product, index|
      begin
        Prices::Recheck.call(product: product)
      rescue Errno::ENOENT
        raise # programmer error: the selector spec file must exist
      rescue StandardError => e
        product.record_failure!(message: "Check failed: #{e.message}")
        Prices::Recheck.broadcast_update(product)
      end

      sleep SLEEP_BETWEEN_SCRAPES if index < products.size - 1
    end
  end
end
