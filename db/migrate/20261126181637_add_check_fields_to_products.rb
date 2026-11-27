class AddCheckFieldsToProducts < ActiveRecord::Migration[8.1]
  def change
    add_column :products, :status, :string, null: false, default: "active"
    add_column :products, :last_checked_at, :datetime, null: true
    add_column :products, :last_scrape_failed_at, :datetime, null: true
    add_column :products, :last_scrape_error, :string, null: true
    add_index :products, :status
  end
end
