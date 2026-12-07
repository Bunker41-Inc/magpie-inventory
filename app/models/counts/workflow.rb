module Counts
  # Small lifecycle operations. Each checks permission and state, and records
  # an audit event.
  module Workflow
    module_function

    # Finishing counting. A count that's already finished is left as it is and answered as done: a second tap, or a
    # finish made offline arriving from both the web app's outbox and the native app's queue (ADR-057).
    def submit!(count:, actor:)
      raise Authorization::NotAuthorized unless count.counter?(actor)
      submitted = count.with_lock do
        next false if count.in_review? || count.completed?
        raise Conflict, "This count was cancelled." if count.voided?
        count.transition_to!(:in_review, submitted_at: Time.current)
        true
      end
      return count unless submitted
      AuditEvent.record("stock_count.submitted", organization: count.organization, user: actor.user, auditable: count)
      Alerts::Notifier.count_submitted(count, actor:)
      Counts::Broadcaster.count_updated(count)
      count
    end

    def request_recount!(count:, actor:, lines:, note: nil)
      raise Authorization::NotAuthorized unless actor.can?("counts.manage") || actor.can?("counts.approve")
      lines = Array(lines)
      raise Error, "Choose at least one line to recount" if lines.empty?
      count.with_lock do
        raise InvalidTransition, "Recounts can only be requested while counting or in review" unless count.in_progress? || count.in_review?
        lines.each do |line|
          raise Conflict, "Line belongs to another count" unless line.stock_count_id == count.id
          line.lock!
          line.update!(round: line.round + 1, counted_quantity: nil, status: "recount", resolution: nil, resolution_note: note,
                       counted_at: nil, first_counted_at: nil, resolved_by: nil)
        end
        count.transition_to!(:in_progress) if count.in_review?
        count.refresh_progress!
      end
      AuditEvent.record("stock_count.recount_requested", organization: count.organization, user: actor.user, auditable: count,
                        data: { line_ids: lines.map(&:id), note: })
      Counts::Broadcaster.count_updated(count)
      count
    end

    def resolve!(count:, actor:, line:, resolution:, note: nil)
      raise Authorization::NotAuthorized unless actor.can?("counts.approve")
      raise InvalidTransition, "Lines can only be resolved during review" unless count.in_review?
      raise Conflict, "Line belongs to another count" unless line.stock_count_id == count.id
      raise Error, "Unknown resolution" unless %w[adjust keep].include?(resolution.to_s)
      line.update!(resolution: resolution.to_s, resolution_note: note.presence, resolved_by: actor.user)
      line
    end

    def void!(count:, actor:, reason:)
      raise Authorization::NotAuthorized unless actor.can?("counts.manage")
      raise Error, "Give a reason for cancelling this count" if reason.blank?
      count.with_lock { count.transition_to!(:voided, voided_at: Time.current, void_reason: reason) }
      AuditEvent.record("stock_count.voided", organization: count.organization, user: actor.user, auditable: count, data: { reason: })
      Counts::Broadcaster.count_updated(count)
      count
    end
  end
end
