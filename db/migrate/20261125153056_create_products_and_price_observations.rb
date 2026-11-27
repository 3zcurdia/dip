class CreateProductsAndPriceObservations < ActiveRecord::Migration[8.1]
  def change
    create_table :products do |t|
      t.string :title, null: false
      t.string :source_url, null: false
      t.string :image_url, null: true
      t.timestamps
    end
    add_index :products, :source_url, unique: true

    create_table :price_observations do |t|
      t.references :product, null: false, foreign_key: true
      t.integer :price_cents, null: false
      t.string :currency, null: false, default: "MXN"
      t.datetime :observed_at, null: false
      t.timestamps
    end
    add_index :price_observations, [ :product_id, :observed_at ]
  end
end
