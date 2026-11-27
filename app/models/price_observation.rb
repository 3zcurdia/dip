class PriceObservation < ApplicationRecord
  belongs_to :product

  scope :chronological, -> { order(observed_at: :asc, id: :asc) }

  validates :price_cents, presence: true, numericality: { greater_than: 0 }
  validates :currency, presence: true
  validates :observed_at, presence: true
end
