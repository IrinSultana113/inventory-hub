
module Api
  module V1
    class InventoriesController < ApplicationController
      before_action :set_inventory
      before_action :authenticate_api_token!

      
    def aggregates
      aggregate_data = @inventory.custom_fields
        .order(:position)
        .filter_map do |field|

        case field.field_type
        when "number"
          values = CustomFieldValue
            .joins(:item)
            .where(items: { inventory_id: @inventory.id })
            .where(custom_field_id: field.id)
            .where.not(value: [nil, ""])
            .pluck(:value)
            .filter_map { |value| BigDecimal(value.to_s, exception: false) }

          {
            field_title: field.title,
            field_type: field.field_type,
            average_value: values.any? ? (values.sum / values.length).round(2).to_f : nil,
            minimum_value: values.min&.to_f,
            maximum_value: values.max&.to_f,
            top_values: nil
          }

        when "string", "text"
          popular_values = CustomFieldValue
            .joins(:item)
            .where(items: { inventory_id: @inventory.id })
            .where(custom_field_id: field.id)
            .where.not(value: [nil, ""])
            .group(:value)
            .count
            .map { |value, count| { value: value, count: count } }
            .sort_by { |entry| [-entry[:count], entry[:value].downcase] }
            .first(5)

          {
            field_title: field.title,
            field_type: field.field_type,
            average_value: nil,
            minimum_value: nil,
            maximum_value: nil,
            top_values: popular_values
          }
        end
      end

      render json: {
        rails_inventory_id: @inventory.id,
        name: @inventory.title,
        imported_at: Time.current,
        aggregates: aggregate_data
        }
      end


      private

      
      def set_inventory
        @inventory = Inventory.find_by(id: params[:id])

        unless @inventory
        render json: { error: "Inventory not found" },
           status: :not_found
        end
      end

      def authenticate_api_token!
        token = request.authorization.to_s.match(/\ABearer (.+)\z/i)&.[](1)

        unless @inventory&.valid_odoo_api_token?(token)
          render json: { error: "Unauthorized" },
           status: :unauthorized
        end
      end
    end
  end
end
