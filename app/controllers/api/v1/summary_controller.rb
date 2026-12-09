module Api
  module V1
    # The numbers on the iPhone app's widgets (ADR-059): stock health as Home's ring counts it (Items::Health, with the
    # member's visible locations' minimums, ADR-074) and the items most in need, out of stock first. The app fetches it with
    # its device token and keeps a copy for the widgets, which never go online themselves.
    class SummaryController < BaseController
      RUNNING_LOW = 5

      before_action -> { require_scope!("read") }

      def show
        health = Items::Health.new(current_organization, membership: current_membership)
        counts = health.counts
        render json: {
          organization: { slug: current_organization.slug, name: current_organization.name },
          # Home's groups (ADR-074): low and out are at or below a minimum and not covered by open orders; on_order is
          # covered; not_stocked is out with no minimum, so not at risk.
          health: {
            healthy: counts["healthy"], low: counts["low"], out: counts["out"], on_order: counts["on_order"], not_stocked: counts["not_stocked"],
            no_minimum: counts["no_min"], total: health.total, healthy_percent: health.healthy_percent, at_risk_percent: health.at_risk_percent
          },
          running_low: running_low(health),
          generated_at: Time.current.iso8601
        }
      end

      private

      def running_low(health)
        out = health.scope("out").includes(:unit).order(:name).limit(RUNNING_LOW).to_a
        low = health.scope("low").includes(:unit).order(:name).limit(RUNNING_LOW - out.size).to_a
        out.map { |item| low_item(item, "out") } + low.map { |item| low_item(item, "low") }
      end

      def low_item(item, status)
        { id: item.id, name: item.name, status:, quantity_on_hand: Quantity.to_api(item.quantity_on_hand), unit: item.unit&.abbreviation }
      end
    end
  end
end
