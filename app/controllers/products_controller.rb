class ProductsController < ApplicationController
  before_action :set_product, only: [ :show, :edit, :update, :pause, :resume, :destroy ]

  # Contract: the tracked products list, sorted by the whitelisted @sort/@dir
  # (default: price change ascending, biggest drop first), one page of the pagy
  # default (20) at a time; @pagy carries the navigation for it.
  def index
    @sort = params[:sort].presence_in(Product::SORT_FIELDS) || "change"
    @dir = params[:dir].presence_in(%w[asc desc]) || "asc"
    @products = Product.sorted_by(@sort, @dir).includes(:price_observations, :alerts)
    @pagy, @products = pagy(:offset, @products)
  end

  # Contract: one product's price history — current price from the latest
  # observation plus the ordered observation list: @observations is the full
  # list (the chart draws every reading) and @page_observations is one page
  # of the pagy default (20) for the history rows, navigated by @pagy. 404
  # when the id names no product.
  def show
    @observations = @product.price_observations.chronological
    @pagy, @page_observations = pagy(:offset, @observations)
  end

  # Contract: the form to add a product by its amazon.com.mx URL.
  def new
    @product = Product.new
  end

  # Contract: the form to set, change or clear the target price. 404 when
  # the id names no product.
  def edit
  end

  # Contract: validates the submitted url and target without scraping. On
  # invalid input re-renders the new form with the inline errors and saves
  # nothing; on valid input saves the product with a placeholder title,
  # enqueues its first page read (Products::FetchJob) and redirects to the
  # list, which shows the product as pending until the job stores its title,
  # image and first observation.
  def create
    @product = Products::Create.call(url: product_params[:url], target_text: product_params[:target_text])

    if @product.persisted?
      redirect_to products_path, notice: "Product added. Dip is reading its first price.", status: :see_other
    else
      render :new, status: :unprocessable_content
    end
  end

  # Contract: sets, changes or clears the target price of one product. A
  # valid target redirects to the product page, an invalid one re-renders the
  # edit form with the inline errors and saves nothing. 404 when the id names
  # no product.
  def update
    @product.target_text = product_params[:target_text]

    if @product.save
      redirect_to product_path(@product), notice: "Target price updated.", status: :see_other
    else
      render :edit, status: :unprocessable_content
    end
  end

  # Contract: pauses tracking (idempotent). 404 when the id names no product.
  def pause
    @product.pause!
    redirect_to product_path(@product), notice: "Tracking paused.", status: :see_other
  end

  # Contract: resumes tracking (idempotent). 404 when the id names no product.
  def resume
    @product.resume!
    redirect_to product_path(@product), notice: "Tracking resumed.", status: :see_other
  end

  # Contract: hard-deletes one product together with its price observations
  # and alerts (dependent: :destroy), freeing its normalized source_url for
  # reuse. 404 when the id names no product.
  def destroy
    @product.destroy
    redirect_to products_path, notice: "Product removed.", status: :see_other
  end

  private

  def set_product
    @product = Product.includes(:price_observations, :alerts).find(params[:id])
  end

  def product_params
    params.require(:product).permit(:url, :target_text)
  end
end
