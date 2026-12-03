class AddOdooApiTokenDigestToInventories < ActiveRecord::Migration[8.1]
  def change
    add_column :inventories, :odoo_api_token_digest, :string
  end
end
