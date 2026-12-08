class LabelsController < ApplicationController
  MAX_LABELS = 1500
  EXTRAS = { "" => "Nothing else", "sku" => "SKU", "price" => "Price", "location" => "Main location", "category" => "Category" }.freeze

  # Labelling items is part of managing items, and labelling places part of managing places.
  before_action do
    authorize!("items.manage") if params[:item_ids].present?
    authorize!("locations.manage") if params[:location_ids].present?
    raise Authorization::NotAuthorized unless can?("items.manage") || can?("locations.manage")
  end

  def new
    @items = current_organization.items.active.where(id: Array(params[:item_ids])).ordered.limit(MAX_LABELS)
    @locations = current_membership.visible_locations.active.where(id: Array(params[:location_ids])).ordered
    @preview_code = @items.first&.code || @locations.first&.code || "I0000EXAMPLE".first(10)
  end

  def create
    template = Labels::Template.find(params[:template])
    entries = item_entries + location_entries
    return redirect_back(fallback_location: items_path, alert: "Choose at least one item or location to label.", status: :see_other) if entries.empty?
    return redirect_back(fallback_location: items_path, alert: "That's more than #{MAX_LABELS} labels — print in smaller batches.", status: :see_other) if entries.size > MAX_LABELS

    remember_template(template.key)
    respond_to do |format|
      # For a Bluetooth label printer in the apps (ADR-063): each label as data, drawn and sent by the page.
      format.json do
        AuditEvent.record("labels.printed", data: { count: entries.size, template: template.key, symbology: params[:symbology], to: "bluetooth" })
        render json: Labels::Drawing.new(entries:, template:, symbology: params[:symbology], base_url: label_base_url)
      end
      format.any do
        pdf = Labels::Sheet.new(entries:, template:, symbology: params[:symbology], base_url: label_base_url, start_position: params[:start_position]).render
        AuditEvent.record("labels.printed", data: { count: entries.size, template: template.key, symbology: params[:symbology] })
        send_data pdf, filename: "labels-#{Date.current}.pdf", type: "application/pdf", disposition: "inline"
      end
    end
  end

  private

  # The next print starts on the same label size: most people only ever buy one kind.
  def remember_template(key)
    return if current_user.preferences["label_template"] == key
    current_user.update_column(:preferences, current_user.preferences.merge("label_template" => key))
  end

  def item_entries
    items = current_organization.items.active.where(id: Array(params[:item_ids])).includes(:category, stock_levels: :location)
    items.flat_map do |item|
      copies = params[:copies] == "quantity" ? [ item.quantity_on_hand.ceil, 1 ].max.clamp(1, 200) : [ params[:copies_each].to_i, 1 ].max.clamp(1, 100)
      Array.new(copies) { Labels::Sheet::Entry.new(code: item.code, title: item.name, subtitle: (item.sku if params[:extra] != "sku"), extra: extra_for(item)) }
    end
  end

  def location_entries
    current_membership.visible_locations.active.where(id: Array(params[:location_ids])).map do |location|
      Labels::Sheet::Entry.new(code: location.code, title: location.name, subtitle: location.ancestors.map(&:name).join(" › ").presence, extra: location.kind_label)
    end
  end

  def extra_for(item)
    case params[:extra]
    when "sku" then item.sku
    when "price" then item.price && helpers.money(item.price)
    when "location" then item.stock_levels.max_by(&:quantity)&.location&.name
    when "category" then item.category&.name
    end
  end

  # Host printed into QR codes. Configure LABEL_BASE_URL in production so labels
  # keep working if the app is reached through another hostname.
  def label_base_url = ENV.fetch("LABEL_BASE_URL", request.base_url)
end
