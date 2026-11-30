class Comment < ApplicationRecord
  include TenantScoped

  COMMENTABLE = %w[Item StockCount PurchaseOrder PickList Job].freeze
  MENTION = /(?<![\w@])@([\p{L}\p{N}][\p{L}\p{N}._-]{0,40})/

  belongs_to :commentable, polymorphic: true
  belongs_to :user

  validates :body, presence: true, length: { maximum: 5000 }
  validates :commentable_type, inclusion: { in: COMMENTABLE }
  validates_same_organization :commentable

  before_validation :resolve_mentions, on: :create

  scope :visible, -> { where(deleted_at: nil) }
  scope :chronological, -> { order(:created_at, :id) }

  def mentioned_users = User.where(id: mentioned_user_ids)

  def url_path
    case commentable
    when StockCount then "/counts/#{commentable_id}"
    when PurchaseOrder then "/purchase_orders/#{commentable_id}"
    when PickList then "/pick_lists/#{commentable_id}"
    when Job then "/jobs/#{commentable_id}"
    else "/items/#{commentable_id}"
    end + "#comments"
  end

  private

  # "@sam" matches an active member whose first name, full name (no spaces)
  # or email name starts with "sam" — only when exactly one member matches.
  def resolve_mentions
    return if organization.nil?
    tokens = body.to_s.scan(MENTION).flatten.map(&:downcase).uniq.first(20)
    members = organization.memberships.active.includes(:user).map(&:user)
    ids = tokens.filter_map do |token|
      matches = members.select do |u|
        [ u.first_name.to_s.downcase, u.name.to_s.downcase.delete(" "), u.email.split("@").first.downcase ].any? { |s| s.start_with?(token) }
      end
      matches.first.id if matches.one?
    end
    self.mentioned_user_ids = (ids - [ user_id ]).uniq
  end
end
