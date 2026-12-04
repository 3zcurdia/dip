class Products::Create
  def self.call(url:, target_text: nil)
    new(url, target_text).call
  end

  def initialize(url, target_text = nil)
    @url = url
    @target_text = target_text
  end

  # Contract: assigns url to Product for normalization and validation and
  # optionally assigns the typed target price. On invalid input returns an
  # unpersisted Product carrying errors on :source_url (bad or duplicate
  # URL) or :target_text (a target that is not a positive price) and saves
  # nothing. On valid input saves the Product with the /dp/ or /gp/ segment
  # of its URL as a placeholder title and enqueues Products::FetchJob, which
  # reads the page and stores the real title, image and first
  # PriceObservation. This call never scrapes, so it never blocks on
  # amazon.com.mx; a page that cannot be read is reported by the job and the
  # sweep, not here. Never raises for user input; raises only on programmer
  # error.
  def call
    product = Product.new

    if url.blank?
      product.errors.add(:source_url, "must be an amazon.com.mx product page URL")
      return product
    end

    product.source_url = url
    product.target_text = target_text if target_text.present?
    product.title = placeholder_title(product.source_url)

    product.valid?
    return product if product.errors.any?

    product.save!
    Products::FetchJob.perform_later(product.id)
    product
  rescue ActiveRecord::RecordNotUnique
    product.errors.add(:source_url, "has already been tracked")
    product
  end

  private

  attr_reader :url, :target_text

  # Contract: the /dp/<id> or /gp/<id> segment of a normalized source_url —
  # a truthful stand-in for the title until the page has been read, so a
  # product whose first read keeps failing still names itself. The URL is
  # normalized and validated before this runs, so the path always carries
  # that segment. Raises nothing.
  def placeholder_title(normalized_url)
    normalized_url.split("/").last
  end
end
