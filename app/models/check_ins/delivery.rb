module CheckIns
  # Sends what's due, every hour (CheckInsJob), so each goes at 10 in the morning where its reader is (ADR-098).
  module Delivery
    module_function

    def run(now: Time.current)
      return unless CheckIns.enabled?
      Organization.where(demo: false, deletion_scheduled_at: nil, created_at: (now - FIRST_MONTH)..).find_each do |organization|
        check_in(organization, now)
      rescue StandardError => e
        Rails.error.report(e, context: { organization_id: organization.id })
      end
      remind_invitations(now)
      tell_expired_invitations(now)
    end

    # The first due that this person can have now; one at most, so the rest wait a week.
    def check_in(organization, now)
      sent_to = []
      Plan.new(organization, now:).due.each do |due|
        user = due.user
        next if sent_to.include?(user.id) || !sendable?(user, organization, now)
        next if CheckInEmail.exists?(organization:, user:, kind: due.kind)
        next if CheckInEmail.where(user:, sent_at: (now - GAP)..).exists?
        begin
          CheckInEmail.create!(organization:, user:, kind: due.kind, sent_at: now)
        rescue ActiveRecord::RecordNotUnique
          next
        end
        CheckInMailer.with(user:, organization:, import: due.import).public_send(due.kind).deliver_later
        sent_to << user.id
      end
    end

    # One reminder, three days in, while a day is left. It carries a second link, so the first still works.
    def remind_invitations(now)
      Invitation.pending.where(reminded_at: nil, created_at: ..(now - REMIND_INVITATION_AFTER), expires_at: (now + 1.day)..)
                .joins(:organization).where(organizations: { demo: false, deletion_scheduled_at: nil })
                .includes(:organization).find_each do |invitation|
        next unless CheckIns.send_hour?(now, organization: invitation.organization)
        # Someone with an account who turned these off doesn't get one either.
        next if (user = User.find_by(email: invitation.email)) && !CheckIns.wanted_by?(user)
        token = invitation.remind!(now)
        CheckInMailer.with(invitation:, token:, organization: invitation.organization).invitation_reminder.deliver_later if token
      end
    end

    # Invitations that ran out unanswered, in one email to whoever sent them, unless the person has since joined or
    # been invited again.
    def tell_expired_invitations(now)
      Invitation.where(accepted_at: nil, revoked_at: nil, expiry_noticed_at: nil, expires_at: (now - TELL_EXPIRED_WITHIN)..now)
                .joins(:organization).where(organizations: { demo: false, deletion_scheduled_at: nil })
                .includes(:organization, :invited_by).group_by { |i| [ i.organization_id, i.invited_by_id ] }.each_value do |invitations|
        organization, inviter = invitations.first.organization, invitations.first.invited_by
        next unless CheckIns.send_hour?(now, user: inviter, organization:)
        next if Invitation.where(id: invitations.map(&:id), expiry_noticed_at: nil).update_all(expiry_noticed_at: now).zero?
        next unless organization.memberships.active.exists?(user: inviter) && sendable?(inviter, organization, now)
        unanswered = invitations.reject { |i| still_coming?(organization, i.email) }
        CheckInMailer.with(user: inviter, organization:, invitations: unanswered).invitations_expired.deliver_later if unanswered.any?
      end
    end

    def sendable?(user, organization, now)
      CheckIns.reachable?(user) && CheckIns.wanted_by?(user) && CheckIns.send_hour?(now, user:, organization:)
    end

    def still_coming?(organization, email)
      organization.invitations.pending.exists?(email:) || organization.memberships.active.joins(:user).exists?(users: { email: })
    end
  end
end
