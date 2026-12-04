class ImportsController < ApplicationController
  # Contract: the form to import a public amazon.com.mx wish list.
  def new
  end

  # Contract: triggers a background import of the submitted wish list URL.
  # A URL that is not an amazon.com.mx wish list enqueues nothing and
  # re-renders the form with the inline error. A valid URL is normalized and
  # handed to Wishlists::ImportJob, then the request redirects to the
  # products list — each imported product appears as it is read, exactly
  # like a hand-added one.
  def create
    @source_url = import_params[:source_url]
    url = Wishlists::Import.normalize_list_url(@source_url)

    if url
      Wishlists::ImportJob.perform_later(url)
      redirect_to products_path, notice: "Importing the wish list. Products appear as they are read.", status: :see_other
    else
      @error = Wishlists::Import::INVALID_URL_MESSAGE
      render :new, status: :unprocessable_content
    end
  end

  private

  def import_params
    params.require(:import).permit(:source_url)
  end
end
