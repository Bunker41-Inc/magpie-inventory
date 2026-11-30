# Small offset paginator. Fetches per+1 rows to know whether a next page
# exists without a COUNT(*) on large tables.
class Paginator
  attr_reader :page, :per, :records

  def initialize(scope, page:, per: 50)
    @page = [ page.to_i, 1 ].max
    @per = per.to_i.clamp(1, 200)
    # An array (rows already worked out in Ruby) is sliced the same way.
    rows = scope.is_a?(Array) ? Array(scope[(@page - 1) * @per, @per + 1]) : scope.offset((@page - 1) * @per).limit(@per + 1).to_a
    @has_next = rows.size > @per
    @records = rows.first(@per)
  end

  def next? = @has_next
  def prev? = page > 1
  def next_page = page + 1
  def prev_page = page - 1
  def empty? = records.empty?
  def first_index = (page - 1) * per + 1
  def last_index = first_index + records.size - 1
end
