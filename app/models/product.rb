class Product < ApplicationRecord
  has_many :price_observations, dependent: :destroy
  has_many :alerts, dependent: :destroy

  scope :ordered, -> { order(created_at: :desc, id: :desc) }

  # The sweep iterates this: active products in a stable checking order.
  scope :checkable, -> { where(status: "active").order(id: :asc) }

  # The sort keys the products list accepts; the controller and the sort links
  # share this whitelist.
  SORT_FIELDS = %w[change price title newest].freeze

  # Contract: returns the tracked products ordered by `sort` in `direction`.
  # "newest" orders by created_at in `direction` (desc = newest first); "price"
  # and "change" order by a SQL expression over the product's observations;
  # "title" orders case-insensitively. Every field is tied off with id in the
  # same direction so equal values keep a stable order. Returns an
  # ActiveRecord::Relation.
  scope :sorted_by, ->(sort, direction) {
    dir = direction.to_s == "desc" ? :desc : :asc

    if sort.to_s == "newest"
      order(created_at: dir, id: dir)
    else
      expression =
        case sort.to_s
        when "price" then Arel.sql(latest_price_sql)
        when "title" then Arel.sql("LOWER(products.title)")
        else Arel.sql(price_change_sql)
        end
      order(expression.public_send(dir), id: :asc)
    end
  }

  # Contract: the first-click direction of a sort field — "desc" only for
  # "newest", "asc" otherwise. Raises nothing.
  def self.default_sort_direction(sort)
    sort.to_s == "newest" ? "desc" : "asc"
  end

  # Rails applies this on assignment and before validation.
  normalizes :source_url, with: ->(source_url) { Product.normalize_url(source_url) if source_url.present? }

  validates :title, presence: true
  validates :source_url, presence: true, uniqueness: true
  validates :status, presence: true, inclusion: { in: [ "active", "paused" ] }
  validates :target_price_cents, numericality: { greater_than: 0 }, allow_nil: true
  validates :target_currency, presence: true
  validate :source_url_is_amazon_mx_product_page
  validate :target_text_is_positive_price

  # Contract: returns the canonical stored form of an amazon.com.mx product
  # URL — https scheme, downcased host, query and fragment dropped, path
  # reduced to its /dp/<id> or /gp/<id> segment. A hostless input (a path
  # such as "/dp/<id>/?coliid=...") is given the www.amazon.com.mx host
  # first. Raises ArgumentError only when raw is nil or blank (programmer
  # error); malformed nonblank input is returned unchanged so model
  # validation can report it.
  def self.normalize_url(raw)
    raise ArgumentError, "url is required" if raw.blank?

    candidate = raw.strip
    candidate = "https://www.amazon.com.mx#{candidate}" if candidate.start_with?("/")
    uri = URI.parse(candidate)
    path = uri.path.to_s
    canonical = path.match(%r{(/dp/|/gp/(?:product/)?)([^/?#]+)})
    canonical_path = canonical ? "#{canonical[1]}#{canonical[2]}" : path

    "https://#{uri.host.to_s.downcase}#{canonical_path}"
  rescue URI::InvalidURIError
    raw
  end

  # Contract: source_url when it is an https URL, nil otherwise — the only
  # form of the URL views may use as a link href (validation already
  # guarantees an https amazon.com.mx URL; this keeps a javascript: or other
  # scheme from ever reaching an href). Raises nothing.
  def store_url
    source_url if URI.parse(source_url.to_s).is_a?(URI::HTTPS)
  rescue URI::InvalidURIError
    nil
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

  # Contract: true when the product has never been checked and holds no
  # price reading yet — the state it is in between Products::Create and the
  # first Products::FetchJob run. False for a product that has a reading or
  # whose check has been recorded, including a failed one. Raises nothing.
  def pending?
    last_checked_at.nil? && price_observations.empty?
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

  # Contract: moves the product out of the sweep by setting status to
  # paused. Pausing an already paused product succeeds unchanged
  # (idempotent). Returns true when the record saves. Raises
  # ActiveRecord::RecordInvalid on validation failure (programmer error;
  # the transition always validates by construction).
  def pause!
    update!(status: "paused")
  end

  # Contract: puts the product back into the sweep by setting status to
  # active. Resuming an already active product succeeds unchanged
  # (idempotent). Returns true when the record saves. Raises
  # ActiveRecord::RecordInvalid on validation failure (programmer error).
  def resume!
    update!(status: "active")
  end

  # Contract: the target price as the user types it, formatted as decimal
  # pesos with two digits ("3000.00" for 300000 cents); nil when no target
  # is set. Raises nothing.
  def target_text
    return nil if target_price_cents.nil?

    "#{target_price_cents / 100}.#{format("%02d", target_price_cents % 100)}"
  end

  # Contract: parses the typed target through Prices::ParsePrice, so the
  # add-time target and the scraped price share one money rule. Blank or nil
  # clears the target; text that is unparseable or not a positive price
  # leaves the current target untouched and makes the record invalid with an
  # error on :target_text. Raises nothing.
  def target_text=(raw)
    @target_text_invalid = false

    if raw.blank?
      self.target_price_cents = nil
      return
    end

    cents = Prices::ParsePrice.call(text: raw)
    if cents.nil? || cents <= 0
      @target_text_invalid = true
      return
    end

    self.target_price_cents = cents
    self.target_currency = "MXN"
  end

  # Contract: true when the product carries a target price; false otherwise.
  # Raises nothing.
  def target_set?
    target_price_cents.present?
  end

  # Contract: true when price_cents is at or below the target; false when no
  # target is set or the price is unknown. Raises nothing.
  def target_hit_by?(price_cents)
    return false if target_price_cents.nil? || price_cents.nil?

    price_cents <= target_price_cents
  end

  # Contract: true when at least one unread alert exists for this product;
  # false otherwise. Raises nothing.
  def has_unread_alert?
    alerts.unread.exists?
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

  def target_text_is_positive_price
    errors.add(:target_text, "must be a positive price") if @target_text_invalid
  end

  def self.latest_price_sql
    "COALESCE((SELECT po.price_cents FROM price_observations po " \
      "WHERE po.product_id = products.id " \
      "ORDER BY po.observed_at DESC, po.id DESC LIMIT 1), 0)"
  end

  def self.earliest_price_sql
    "COALESCE((SELECT po.price_cents FROM price_observations po " \
      "WHERE po.product_id = products.id " \
      "ORDER BY po.observed_at ASC, po.id ASC LIMIT 1), 0)"
  end

  def self.price_change_sql
    "(#{latest_price_sql} - #{earliest_price_sql})"
  end
end
