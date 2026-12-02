class AddSalesforceFieldsToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :salesforce_access_token, :text
    add_column :users, :salesforce_refresh_token, :text
    add_column :users, :salesforce_instance_url, :string
    add_column :users, :salesforce_connected_at, :datetime
  end
end