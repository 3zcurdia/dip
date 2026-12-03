class AddTargetsAndCreateAlerts < ActiveRecord::Migration[8.1]
  def change
    add_column :products, :target_price_cents, :integer, null: true
    add_column :products, :target_currency, :string, null: false, default: "MXN"

    create_table :alerts do |t|
      t.references :product, null: false, foreign_key: true
      t.integer :price_cents, null: false
      t.string :currency, null: false, default: "MXN"
      t.integer :target_cents, null: false
      t.datetime :read_at, null: true
      t.timestamps
    end

    add_index :alerts, [ :product_id, :read_at ]
  end
end
