# The platform-neutral scan endpoint. Web camera, keyboard-wedge scanners and
# the native iOS/Android scanners all POST here with the same contract:
#
#   POST /o/:org/scan  { code:, symbology:, mode: lookup|adjust|move|capture|count|checkout|receive|waste|deliver|use, context: {} }
#
# and receive { status: found|unknown|invalid, kind:, item:, location:, unit:, next_url:, message: }.
# In lookup mode the item also carries on_hand, sku, where, places and photo_url,
# and a unit its status_label and where, for the Scan page's tape (ADR-081).
# Workflows decide what to do with the result; no business logic lives in the
# native apps.
class ScansController < ApplicationController
  MODES = %w[lookup adjust move capture checkout return receive waste deliver use].freeze

  # The Scan page (ADR-081): a scanner head that looks codes up and shows what they are. It's the same for everyone and
  # holds nothing but the page itself, so the device keeps it for offline use (ADR-049), where it looks codes up on the
  # device's copy of the items and places. Not with a message on it, from ?code= or a typed code without JavaScript.
  def show
    if params[:code].blank?
      response.headers["X-Offline-Cacheable"] = "1" if flash.empty?
      return
    end
    resolution = Barcodes::Resolver.call(organization: current_organization, membership: current_membership,
                                         value: params[:code], symbology: params[:symbology])
    payload = ScanPayload.new(self, resolution, "lookup").to_h
    if payload[:next_url] && resolution.found?
      redirect_to payload[:next_url]
    else
      @unknown = payload
    end
  end

  def create
    rate_limit_scans!
    mode = params[:mode].presence_in(MODES) || "lookup"
    resolution = Barcodes::Resolver.call(organization: current_organization, membership: current_membership,
                                         value: params[:code], symbology: params[:symbology])
    payload = ScanPayload.new(self, resolution, mode).to_h

    respond_to do |format|
      format.json { render json: payload }
      format.html do
        if payload[:next_url]
          redirect_to payload[:next_url], status: :see_other
        else
          redirect_to scan_path, alert: payload[:message], status: :see_other
        end
      end
    end
  end

  private

  # Generous (hardware scanners are fast) but bounded per user, or per address for the shared demo account (ADR-046).
  def rate_limit_scans!
    who = current_user.demo? ? "demo:#{request.remote_ip}" : current_user.id
    key = "scan-rate:#{who}:#{Time.current.to_i / 60}"
    count = Rails.cache.increment(key, 1, expires_in: 2.minutes) || 1
    raise Authorization::NotAuthorized, "Too many scans — slow down a little" if count > 600
  end

  # Serializes a resolution for the scanner contract.
  class ScanPayload
    def initialize(controller, resolution, mode)
      @c, @r, @mode = controller, resolution, mode
    end

    def to_h
      base = { status: @r.status, kind: @r.kind, value: @r.value, mode: @mode }
      return base.merge(message: "That code couldn't be read. Try again or type it in.") if @r.status == :invalid
      return base.merge(message: "No item or location has the code #{@r.value}.", next_url: unknown_url) if @r.unknown?

      item = @r.item
      base.merge(
        item: item && item_json(item),
        unit: (@r.kind == :unit ? unit_json(@r.record) : nil),
        location: (@r.kind == :location ? { id: @r.record.id, name: @r.record.path_name, url: @c.location_path(@r.record) } : nil),
        message: item ? item.name : @r.record.name,
        next_url: next_url
      ).compact
    end

    private

    def item_json(item)
      json = { id: item.id, name: item.name, quantity: item.quantity_on_hand.to_s("F"), unit: item.unit_label,
               serialized: item.serialized?, url: @c.item_path(item) }
      return json unless @mode == "lookup"
      # What the Scan page's tape shows (ADR-081): on hand as the app writes it, the SKU, where most of it is and in how
      # many places (the ones this person can see), and its picture.
      levels = stocked_levels(item)
      json.merge(on_hand: Quantity.format(item.quantity_on_hand, item), sku: item.sku.presence,
                 where: levels.first&.location&.path_name, places: levels.size,
                 photo_url: (@c.helpers.attachment_path(item.photos.first, variant: :thumb) if item.photos.attached?))
    end

    def unit_json(unit)
      json = { id: unit.id, serial_number: unit.serial_number, status: unit.status }
      @mode == "lookup" ? json.merge(status_label: unit.status_label, where: unit.location&.path_name) : json
    end

    # Most first; the same amount by id, so the order never depends on how names sort.
    def stocked_levels(item)
      membership = @c.helpers.current_membership
      levels = item.stock_levels.where.not(quantity: 0).includes(:location)
      levels = levels.where(location_id: membership.visible_locations.select(:id)) if membership.restricted_to_locations?
      levels.sort_by { |level| [ -level.quantity, level.id ] }
    end

    def next_url
      if @r.kind == :location
        case @mode
        when "adjust" then @c.new_adjustment_path(location_id: @r.record.id)
        when "deliver" then @c.new_adjustment_path(location_id: @r.record.id, change: "add", return_to: "deliveries")
        when "waste" then @c.waste_path
        when "use" then @c.usage_path
        when "move" then @c.new_transfer_path(from_location_id: @r.record.id)
        else @c.location_path(@r.record)
        end
      else
        item = @r.item
        case @mode
        when "adjust" then @c.new_adjustment_path(item_id: item.id)
        when "deliver" then @c.new_adjustment_path(item_id: item.id, change: "add", return_to: "deliveries")
        when "waste" then @c.waste_path(item_id: item.id)
        when "use" then @c.usage_path(item_id: item.id)
        when "move" then @c.new_transfer_path(item_id: item.id)
        when "checkout" then @c.new_checkout_path(item_id: item.id)
        when "return" then @c.checkouts_path(item_id: item.id)
        when "capture" then nil
        else @c.item_path(item)
        end
      end
    end

    # Unknown codes never change stock; they offer to create or link an item.
    def unknown_url
      return nil if @mode == "capture"
      @c.helpers.can?("items.manage") ? @c.new_item_path(barcode: @r.value) : nil
    end
  end
end
