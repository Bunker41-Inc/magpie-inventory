module CheckIns
  # Each morning, for the team at the support address: organizations in their first month and how far each has got,
  # and the check-ins that went out, so someone can write to whoever is stuck themselves (ADR-098).
  class Summary
    Row = Data.define(:organization, :owners, :items, :imports, :counts_started, :counts_finished, :members, :invited, :last_seen) do
      def new_since?(time) = organization.created_at >= time
    end
    Sent = Data.define(:what, :email, :organization, :at)

    LIMIT = 50
    WHAT = {
      "import" => "Import didn't finish", "items" => "Getting your items in", "first_count" => "Ready for your first count?",
      "quiet" => "Did it fit?", "invitation_reminder" => "Invitation reminder"
    }.freeze

    attr_reader :since, :now

    def initialize(now: Time.current)
      @now, @since = now, now - 1.day
    end

    def any? = rows.any? || sent.any?
    def new_rows = rows.select { |row| row.new_since?(since) }

    def rows
      @rows ||= Organization.where(demo: false, created_at: (now - FIRST_MONTH)..).order(created_at: :desc).limit(LIMIT).map do |org|
        imports = org.imports.where(kind: "items")
        Row.new(organization: org, owners: org.owners.order(:name).to_a, items: org.items.count, imports: imports.group(:status).count,
                counts_started: org.stock_counts.where.not(status: %w[draft voided]).count, counts_finished: org.stock_counts.where(status: "completed").count,
                members: org.memberships.active.count, invited: org.invitations.pending.count, last_seen: CheckIns.last_seen(org))
      end
    end

    def sent
      @sent ||= begin
        check_ins = CheckInEmail.where(sent_at: since..now).includes(:user, :organization).map do |e|
          Sent.new(what: WHAT.fetch(e.kind), email: e.user.email, organization: e.organization, at: e.sent_at)
        end
        reminders = Invitation.where(reminded_at: since..now).includes(:organization).map do |i|
          Sent.new(what: WHAT["invitation_reminder"], email: i.email, organization: i.organization, at: i.reminded_at)
        end
        (check_ins + reminders).sort_by(&:at)
      end
    end
  end
end
