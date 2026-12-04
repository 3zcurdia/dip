class ProductsController < InertiaController
  def index
    render inertia: "products/index", props: { products: products_props }
  end

  # Contract: one product's price history — current price from the latest
  # observation plus the full ordered observation list. 404 when the id
  # names no product.
  def show
    product = Product.includes(:price_observations, :alerts).find(params[:id])

    render inertia: "products/show", props: {
      product: product_props(product),
      observations: observations_props(product)
    }
  end

  # Contract: validates the submitted url and target without scraping. On
  # invalid input re-renders products/index with the inline errors and saves
  # nothing; on valid input saves the product with a placeholder title,
  # enqueues its first page read (Products::FetchJob) and redirects to the
  # list, so the redirect returns in milliseconds instead of waiting on
  # amazon.com.mx. The list shows that product as pending until the job
  # stores its title, image and first observation. 404 never happens here.
  def create
    product = Products::Create.call(url: product_params[:url], target_text: product_params[:target_text])

    if product.persisted?
      redirect_to products_path, status: :see_other
    else
      render inertia: "products/index",
        props: { products: products_props, errors: product.errors.to_hash },
        status: :unprocessable_content
    end
  end

  # Contract: triggers a background import of the submitted wish list URL.
  # A URL that is not an amazon.com.mx wish list enqueues nothing and
  # re-renders products/index with the inline error nested under "import"
  # (so it cannot be mistaken for the add-product form's errors). A valid
  # URL is normalized and handed to Wishlists::ImportJob, then the request
  # redirects to the list — each imported product appears as it is read,
  # exactly like a hand-added one. 404 never happens here (the action takes
  # no id).
  def import
    url = Wishlists::Import.normalize_list_url(import_params[:source_url])

    if url
      Wishlists::ImportJob.perform_later(url)
      redirect_to products_path, status: :see_other
    else
      render inertia: "products/index",
        props: { products: products_props, errors: { import: { source_url: [ Wishlists::Import::INVALID_URL_MESSAGE ] } } },
        status: :unprocessable_content
    end
  end

  # Contract: sets, changes or clears the target price of one product. The
  # typed target is parsed and validated by the model, so this action only
  # assigns it and branches on the save: a valid target redirects to the
  # product page, an invalid one re-renders that page with the inline errors
  # and saves nothing. 404 when the id names no product.
  def update
    product = Product.find(params[:id])
    product.target_text = product_params[:target_text]

    if product.save
      redirect_to product_path(product), status: :see_other
    else
      render inertia: "products/show",
        props: {
          product: product_props(product),
          observations: observations_props(product),
          errors: product.errors.to_hash
        },
        status: :unprocessable_content
    end
  end

  # Contract: pauses tracking for one product and returns it to the product
  # page. Pausing an already paused product succeeds unchanged (idempotent).
  # 404 when the id names no product.
  def pause
    product = Product.find(params[:id])
    product.pause!

    redirect_to product_path(product), status: :see_other
  end

  # Contract: resumes tracking for one product and returns it to the product
  # page. Resuming an already active product succeeds unchanged (idempotent).
  # 404 when the id names no product.
  def resume
    product = Product.find(params[:id])
    product.resume!

    redirect_to product_path(product), status: :see_other
  end

  # Contract: hard-deletes one product together with its price observations
  # and alerts (dependent: :destroy) and returns to the tracked list, freeing
  # its normalized source_url for reuse. 404 when the id names no product.
  def destroy
    product = Product.find(params[:id])
    product.destroy

    redirect_to products_path, status: :see_other
  end

  private

  def product_params
    params.require(:product).permit(:url, :target_text)
  end

  def import_params
    params.require(:import).permit(:source_url)
  end

  def products_props
    Product.ordered.includes(:price_observations, :alerts).map do |product|
      observation = product.current_observation
      {
        id: product.id,
        title: product.title,
        image_url: product.image_url,
        source_url: product.source_url,
        status: product.status,
        pending: product.pending?,
        price_cents: observation&.price_cents,
        currency: observation&.currency,
        change_cents: product.price_change_cents,
        observations_count: product.price_observations.size,
        target_price_cents: product.target_price_cents,
        target_currency: product.target_currency,
        last_scrape_error: product.last_scrape_error,
        has_unread_alert: product.has_unread_alert?
      }
    end
  end

  def product_props(product)
    latest = product.current_observation
    observations = product.price_observations.chronological
    {
      id: product.id,
      title: product.title,
      image_url: product.image_url,
      source_url: product.source_url,
      status: product.status,
      pending: product.pending?,
      price_cents: latest&.price_cents,
      currency: latest&.currency,
      change_cents: product.price_change_cents,
      observations_count: observations.size,
      last_checked_at: product.last_checked_at,
      last_scrape_failed_at: product.last_scrape_failed_at,
      last_scrape_error: product.last_scrape_error,
      target_price_cents: product.target_price_cents,
      target_currency: product.target_currency,
      has_unread_alert: product.has_unread_alert?
    }
  end

  def observations_props(product)
    product.price_observations.chronological.map do |observation|
      {
        price_cents: observation.price_cents,
        currency: observation.currency,
        observed_at: observation.observed_at
      }
    end
  end
end
