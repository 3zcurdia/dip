class Alert < ApplicationRecord
  belongs_to :product

  scope :unread, -> { where(read_at: nil) }
  scope :ordered, -> { order(created_at: :desc, id: :desc) }

  validates :price_cents, presence: true, numericality: { greater_than: 0 }
  validates :currency, presence: true
  validates :target_cents, presence: true, numericality: { greater_than: 0 }

  # Contract: marks the alerts whose id is in ids as read at the current UTC
  # time; alerts that are already read do not change. Returns the number of
  # alerts marked, 0 when ids is empty. Raises nothing.
  def self.mark_viewed!(ids)
    unread.where(id: ids).update_all(read_at: Time.current.utc)
  end
end
