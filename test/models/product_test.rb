require "test_helper"

class ProductTest < ActiveSupport::TestCase
  test "normalize_url canonicalizes dp URLs" do
    raw = "http://WWW.amazon.com.mx/Silla-Gamer/dp/B0MT01?tag=aff-20&ref=sr_1_1#reviews"
    assert_equal "https://www.amazon.com.mx/dp/B0MT01", Product.normalize_url(raw)

    gp = "https://amazon.com.mx/gp/product/B0MT02?psc=1"
    assert_equal "https://amazon.com.mx/gp/product/B0MT02", Product.normalize_url(gp)
  end

  test "source_url is normalized on assignment and before validation" do
    product = Product.new(title: "La silla gamer", source_url: "http://WWW.amazon.com.mx/Silla/dp/B0MT06?tag=aff")
    assert_equal "https://www.amazon.com.mx/dp/B0MT06", product.source_url

    product.source_url << "?ref=other"
    product.valid?

    assert_equal "https://www.amazon.com.mx/dp/B0MT06", product.source_url
  end

  test "source_url uniqueness rejects normalized duplicates" do
    Product.create!(title: "La silla gamer", source_url: "https://www.amazon.com.mx/Silla/dp/B0MT03?tag=aff")

    duplicate = Product.new(title: "Otra silla", source_url: "https://www.amazon.com.mx/Otra/dp/B0MT03?ref=other")

    refute duplicate.valid?
    assert duplicate.errors.of_kind?(:source_url, :taken)
  end

  test "price_change_cents is zero with one observation" do
    product = Product.create!(title: "La silla gamer", source_url: "https://www.amazon.com.mx/dp/B0MT04")
    product.price_observations.create!(price_cents: 249_900, currency: "MXN", observed_at: Time.utc(2026, 11, 24, 10))

    assert_equal 0, product.price_change_cents
  end

  test "current_price_cents follows latest observation" do
    product = Product.create!(title: "La silla gamer", source_url: "https://www.amazon.com.mx/dp/B0MT05")
    newest = product.price_observations.create!(price_cents: 239_900, currency: "MXN", observed_at: Time.utc(2026, 11, 25, 10))
    product.price_observations.create!(price_cents: 249_900, currency: "MXN", observed_at: Time.utc(2026, 11, 24, 10))

    assert_equal 239_900, product.current_price_cents
    assert_equal newest, product.current_observation
  end
end
