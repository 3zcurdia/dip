# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_11_27_220430) do
  create_table "alerts", force: :cascade do |t|
    t.integer "product_id", null: false
    t.integer "price_cents", null: false
    t.string "currency", default: "MXN", null: false
    t.integer "target_cents", null: false
    t.datetime "read_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["product_id", "read_at"], name: "index_alerts_on_product_id_and_read_at"
    t.index ["product_id"], name: "index_alerts_on_product_id"
  end

  create_table "price_observations", force: :cascade do |t|
    t.integer "product_id", null: false
    t.integer "price_cents", null: false
    t.string "currency", default: "MXN", null: false
    t.datetime "observed_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["product_id", "observed_at"], name: "index_price_observations_on_product_id_and_observed_at"
    t.index ["product_id"], name: "index_price_observations_on_product_id"
  end

  create_table "products", force: :cascade do |t|
    t.string "title", null: false
    t.string "source_url", null: false
    t.string "image_url"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "status", default: "active", null: false
    t.datetime "last_checked_at"
    t.datetime "last_scrape_failed_at"
    t.string "last_scrape_error"
    t.integer "target_price_cents"
    t.string "target_currency", default: "MXN", null: false
    t.index ["source_url"], name: "index_products_on_source_url", unique: true
    t.index ["status"], name: "index_products_on_status"
  end

  add_foreign_key "alerts", "products"
  add_foreign_key "price_observations", "products"
end
