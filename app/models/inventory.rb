class Inventory < ApplicationRecord
  belongs_to :user

  has_many :custom_fields, dependent: :destroy
  has_many :items, dependent: :destroy
  has_many :inventory_accesses, dependent: :destroy
  has_many :authorized_users, through: :inventory_accesses, source: :user
  has_many :discussion_posts, -> { order(created_at: :asc, id: :asc) }, dependent: :destroy
  
  validates :title, presence: true
  validates :category, presence: true
  validates_with ::CustomIdFormatValidator, attributes: [:custom_id_format]

  scope :public_inventories, -> { where(is_public: true) }
  scope :private_inventories, -> { where(is_public: false) }

  DEFAULT_CUSTOM_ID_FORMAT = [
    { "type" => "fixed_text", "value" => "ITEM-" },
    { "type" => "sequence", "format" => "D4" }
  ].freeze

  attribute :custom_id_format, default: -> {
    DEFAULT_CUSTOM_ID_FORMAT.map(&:dup)
  }

  def effective_custom_id_format
    custom_id_format.presence || DEFAULT_CUSTOM_ID_FORMAT.map(&:dup)
  end

  def generate_odoo_api_token!
    token = SecureRandom.hex(32)
    update!(odoo_api_token_digest: Digest::SHA256.hexdigest(token))
    token
  end

  def valid_odoo_api_token?(token)
    return false if token.blank? || odoo_api_token_digest.blank?

    digest = Digest::SHA256.hexdigest(token)

    ActiveSupport::SecurityUtils.secure_compare(
      odoo_api_token_digest,
      digest
    )
  end

  def can_write_items?(user)
    return false unless user
    return false unless user.active_for_authentication?

    user.admin? ||
      user_id == user.id ||
      is_public? ||
      inventory_accesses.exists?(user_id: user.id)
  end
end
