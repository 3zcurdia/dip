class PriceObservation < ApplicationRecord
  belongs_to :product

  scope :chronological, -> { order(observed_at: :asc, id: :asc) }

  validates :price_cents, presence: true, numericality: { greater_than: 0 }
  validates :currency, presence: true
  validates :observed_at, presence: true

  # Contract: records one reading of price_cents for product at observed_at,
  # keeping a run of consecutive readings at one price down to two rows — the
  # run's first and its last:
  #   - a price that differs from the latest reading, or the product's first
  #     reading ever, is inserted and starts a run;
  #   - the same price while the run holds only its first reading inserts the
  #     run's last reading;
  #   - the same price while the run already holds both moves the last
  #     reading's observed_at to observed_at.
  # Returns the persisted observation carrying the reading (new or refreshed).
  # Reads the tail of the history in one indexed query, so an hourly sweep of
  # an unchanged price keeps two rows instead of growing one per check.
  # Raises ActiveRecord::RecordInvalid when the reading fails validation
  # (programmer error). The caller owns the rest of the check's transaction.
  def self.record_reading(product:, price_cents:, currency:, observed_at:)
    tail = product.price_observations.chronological.last(2)
    latest = tail.last
    previous = tail[-2]

    if carries?(latest, price_cents, currency) && carries?(previous, price_cents, currency)
      latest.update!(observed_at: observed_at)
      latest
    else
      product.price_observations.create!(
        price_cents: price_cents,
        currency: currency,
        observed_at: observed_at
      )
    end
  end

  # Contract: { product_id => [first, latest] } for the given products, by
  # observed_at then id; both are the same reading when there is only one, and
  # a product with no reading has no key. Runs one query. Raises nothing.
  def self.first_and_latest_by_product(product_ids)
    ranked = where(product_id: product_ids).select(
      "price_observations.*",
      "ROW_NUMBER() OVER (PARTITION BY product_id ORDER BY observed_at ASC, id ASC) AS oldest_rank",
      "ROW_NUMBER() OVER (PARTITION BY product_id ORDER BY observed_at DESC, id DESC) AS newest_rank"
    )

    from(ranked, :price_observations)
      .where("oldest_rank = 1 OR newest_rank = 1")
      .chronological
      .group_by(&:product_id)
      .transform_values { |readings| [ readings.first, readings.last ] }
  end

  # Contract: rewrites every product's history so a run of consecutive
  # readings at one price holds at most its first and its last reading,
  # deleting the readings in between — the rule record_reading keeps from now
  # on, applied to history written before it existed. Returns the number of
  # observations deleted (0 when the history already satisfies the rule, so
  # running it twice is safe). The deleted readings cannot be restored. Raises
  # nothing.
  def self.collapse_runs
    deleted = 0

    order(:product_id, :observed_at, :id).slice_when do |previous, current|
      previous.product_id != current.product_id ||
        previous.price_cents != current.price_cents ||
        previous.currency != current.currency
    end.each do |run|
      next if run.size <= 2

      where(id: run[1...-1].map(&:id)).delete_all
      deleted += run.size - 2
    end

    deleted
  end

  # Contract: true when observation carries exactly this reading; false for
  # nil, which stands for "no reading yet". Raises nothing.
  def self.carries?(observation, price_cents, currency)
    !observation.nil? && observation.price_cents == price_cents && observation.currency == currency
  end
  private_class_method :carries?
end
