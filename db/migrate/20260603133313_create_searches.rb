class CreateSearches < ActiveRecord::Migration[8.0]
  def change
    create_table :searches do |t|
      t.string :query, null: false
      t.text :result
      # JSON-encoded list of Wikipedia pages Claude actually consulted.
      t.text :sources

      t.timestamps
    end

    add_index :searches, :created_at
  end
end
