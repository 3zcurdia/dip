class ProductsController < InertiaController
  def index
    render inertia: "products/index", props: { products: products_props }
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
