class Product < ApplicationRecord
  has_many :price_observations, dependent: :destroy

  scope :ordered, -> { order(created_at: :desc, id: :desc) }

  # The sweep iterates this: active products in a stable checking order.
  scope :checkable, -> { where(status: "active").order(id: :asc) }

  # Rails applies this on assignment and before validation.
  normalizes :source_url, with: ->(source_url) { Product.normalize_url(source_url) if source_url.present? }

  validates :title, presence: true
  validates :source_url, presence: true, uniqueness: true
  validates :status, presence: true, inclusion: { in: [ "active", "paused" ] }
  validate :source_url_is_amazon_mx_product_page

  # Contract: returns the canonical stored form of an amazon.com.mx product
  # URL — https scheme, downcased host, query and fragment dropped, path
  # reduced to its /dp/<id> or /gp/<id> segment. Raises ArgumentError only
  # when raw is nil or blank (programmer error); malformed nonblank input is
  # returned unchanged so model validation can report it.
  def self.normalize_url(raw)
    raise ArgumentError, "url is required" if raw.blank?

    uri = URI.parse(raw.strip)
    path = uri.path.to_s
    canonical = path.match(%r{(/dp/|/gp/(?:product/)?)([^/?#]+)})
    canonical_path = canonical ? "#{canonical[1]}#{canonical[2]}" : path

    "https://#{uri.host.to_s.downcase}#{canonical_path}"
  rescue URI::InvalidURIError
    raw
  end

  # Contract: the latest observation by observed_at then id; nil when the
  # product has no observations.
  def current_observation
    price_observations.chronological.last
  end

  # Contract: the current price in integer minor units; nil when no
  # observation exists.
  def current_price_cents
    current_observation&.price_cents
  end

  # Contract: current minus first observation in integer minor units;
  # 0 when fewer than two observations exist.
  def price_change_cents
    first = price_observations.chronological.first
    last = price_observations.chronological.last
    return 0 if first.nil? || last.nil? || first.id == last.id

    last.price_cents - first.price_cents
  end

  # Contract: marks a check as run at `at` and clears any earlier scrape
  # failure marker. Returns true. Raises ActiveRecord::RecordInvalid on
  # validation failure (programmer error). Creates no observation.
  def record_success!(at: Time.current)
    update!(last_checked_at: at, last_scrape_failed_at: nil, last_scrape_error: nil)
    true
  end

  # Contract: marks a failed check at `at` and stores the failure message
  # truncated to 255 characters, leaving the last known price untouched.
  # Returns true. Raises ActiveRecord::RecordInvalid on validation failure
  # (programmer error). Creates no observation.
  def record_failure!(message:, at: Time.current)
    update!(
      last_checked_at: at,
      last_scrape_failed_at: at,
      last_scrape_error: message.to_s.truncate(255)
    )
    true
  end

  private

  def source_url_is_amazon_mx_product_page
    return if source_url.blank?

    uri = URI.parse(source_url)
    host = uri.host.to_s.downcase
    amazon_mx = host == "amazon.com.mx" || host.end_with?(".amazon.com.mx")
    product_path = uri.path.to_s.match?(%r{/(?:dp|gp)/[^/]+})
    errors.add(:source_url, "must be an amazon.com.mx product page URL") unless amazon_mx && product_path
  rescue URI::InvalidURIError
    errors.add(:source_url, "must be an amazon.com.mx product page URL")
  end
end
