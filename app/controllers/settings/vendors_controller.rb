module Settings
  class VendorsController < BaseController
    before_action -> { authorize!("purchasing.manage") }, except: %i[index show]
    before_action :set_vendor, only: %i[show edit update destroy restore lead_time]

    def index
      @vendors = current_organization.vendors.active.ordered
      @archived = current_organization.vendors.archived.ordered
    end

    def show
      @items = @vendor.items.active.ordered.limit(50)
    end
    def new = @vendor = current_organization.vendors.build
    def edit; end

    def create
      @vendor = current_organization.vendors.build(vendor_params)
      if @vendor.save
        AuditEvent.record("vendor.created", auditable: @vendor, data: { name: @vendor.name })
        redirect_to settings_vendor_path(@vendor), notice: "Vendor added."
      else
        render :new, status: :unprocessable_content
      end
    end

    def update
      if @vendor.update(vendor_params)
        AuditEvent.record_changes("vendor.updated", @vendor)
        redirect_to settings_vendor_path(@vendor), notice: "Saved."
      else
        render :edit, status: :unprocessable_content
      end
    end

    def destroy
      @vendor.archive!
      AuditEvent.record("vendor.archived", auditable: @vendor, data: { name: @vendor.name })
      redirect_to settings_vendors_path, notice: "#{@vendor.name} archived. You can bring it back from Archived vendors.", status: :see_other
    end

    # Sets the lead time to how long the vendor's orders usually take (Purchasing::LeadTimes, ADR-078), when someone
    # chooses to: what's learned never replaces what was typed by itself.
    def lead_time
      learned = @vendor.learned_lead_time
      return redirect_to(settings_vendor_path(@vendor), alert: "There aren't enough deliveries yet to tell.", status: :see_other) unless learned
      @vendor.update!(lead_time_days: learned.days)
      AuditEvent.record("vendor.updated", auditable: @vendor, data: { changes: @vendor.saved_changes.slice("lead_time_days"), from: "learned_lead_time", orders: learned.orders })
      redirect_to settings_vendor_path(@vendor), notice: "Lead time set to #{helpers.pluralize(learned.days, 'day')}, as #{@vendor.name}'s last #{helpers.pluralize(learned.orders, 'order')} usually took.", status: :see_other
    end

    def restore
      @vendor.restore!
      AuditEvent.record("vendor.restored", auditable: @vendor, data: { name: @vendor.name })
      redirect_to settings_vendor_path(@vendor), notice: "#{@vendor.name} is back in your vendor lists.", status: :see_other
    end

    private

    def set_vendor = @vendor = current_organization.vendors.find(params[:id])
    def vendor_params = params.expect(vendor: %i[name contact_name email phone website address account_number lead_time_days notes])
  end
end
