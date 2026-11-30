module Api
  module V1
    # Native apps and integrations resolve scanned codes through the same
    # resolver as the web scanner (tenant-scoped, untrusted input).
    class ScansController < BaseController
      before_action -> { require_scope!("read") }

      def create
        r = Barcodes::Resolver.call(organization: current_organization, membership: current_membership, value: params.require(:code), symbology: params[:symbology])
        body = { status: r.status, kind: r.kind, value: r.value }
        body[:item] = Serializers.item(r.item) if r.item
        body[:serial_unit] = { id: r.record.id, serial_number: r.record.serial_number, status: r.record.status } if r.kind == :unit
        body[:location] = Serializers.location(r.record) if r.kind == :location
        render json: body
      end
    end
  end
end
