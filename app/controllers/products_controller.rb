class ProductsController < InertiaController
  def index
    render inertia: "products/index", props: { products: products_props }
  end

  # Contract: one product's price history — current price from the latest
  # observation plus the full ordered observation list. 404 when the id
  # names no product.
  def show
    product = Product.includes(:price_observations).find(params[:id])
    latest = product.current_observation
    observations = product.price_observations.chronological

    render inertia: "products/show", props: {
      product: {
        id: product.id,
        title: product.title,
        image_url: product.image_url,
        source_url: product.source_url,
        status: product.status,
        price_cents: latest&.price_cents,
        currency: latest&.currency,
        change_cents: product.price_change_cents,
        observations_count: observations.size,
        last_checked_at: product.last_checked_at,
        last_scrape_failed_at: product.last_scrape_failed_at,
        last_scrape_error: product.last_scrape_error
      },
      observations: observations.map do |observation|
        {
          price_cents: observation.price_cents,
          currency: observation.currency,
          observed_at: observation.observed_at
        }
      end
    }
  end

  def create
    product = Products::Create.call(url: product_params[:url])

    if product.persisted?
      redirect_to products_path, status: :see_other
    else
      render inertia: "products/index",
        props: { products: products_props, errors: product.errors.to_hash },
        status: :unprocessable_content
    end
  end

  private

  def product_params
    params.require(:product).permit(:url)
  end

  def products_props
    Product.ordered.includes(:price_observations).map do |product|
      observation = product.current_observation
      {
        id: product.id,
        title: product.title,
        image_url: product.image_url,
        source_url: product.source_url,
        price_cents: observation&.price_cents,
        currency: observation&.currency,
        change_cents: product.price_change_cents,
        observations_count: product.price_observations.size
      }
    end
  end
end
