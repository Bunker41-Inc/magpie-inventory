module Counts
  # Live updates for everyone viewing a count. Streams are signed per count and
  # subscriptions are authorized by TenantStreamsChannel (membership check).
  # Counter-facing partials never include expected quantities for blind counts.
  module Broadcaster
    module_function

    def line_updated(line)
      count = line.stock_count
      ActiveRecord.after_all_transactions_commit do
        Turbo::StreamsChannel.broadcast_replace_to(
          [ count, :counting ], target: ActionView::RecordIdentifier.dom_id(line),
          partial: "stock_counts/line", locals: { line:, count:, live: true }
        )
        Turbo::StreamsChannel.broadcast_replace_to(
          [ count, :counting ], target: ActionView::RecordIdentifier.dom_id(count, :progress),
          partial: "stock_counts/progress", locals: { count: count.reload }
        )
      end
    end

    def count_updated(count)
      ActiveRecord.after_all_transactions_commit do
        Turbo::StreamsChannel.broadcast_refresh_to([ count, :counting ])
      end
    end
  end
end
