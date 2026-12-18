require "csv"
require "zip"

module Reports
  # Everything an organization has in Magpie, as one ZIP: the inventory workbook (FullExport) to read, a CSV of every
  # table its data lives in (counts, orders, check-outs, the audit log and the rest) for a complete
  # copy, and every photo and file uploaded to it. This is what "export everything" promises, before an organization
  # is deleted and at any other time.
  #
  # Only for people who can see the whole organization (every place, and costs): the CSVs are whole tables. Anyone
  # else who can export gets the workbook, which follows what they can see. Written to a file as it goes, so photos
  # never all sit in memory.
  class Archive
    # Tables with an organization_id that aren't the organization's data: one person's screen state, device and sync
    # bookkeeping, credentials, past export files, delivery logs (webhooks, notifications, getting-started emails,
    # ADR-098), and usage rates (worked out again from the stock history every night, ADR-078). Every other one is
    # exported, and test/models/archive_test.rb lists them, so a new table is a deliberate choice.
    SKIPPED_TABLES = %w[api_tokens check_in_emails exports favorites import_rows notifications number_sequences offline_mutations
                        push_devices recent_views sync_tombstones usage_rates webhook_deliveries].freeze
    # Never written: a webhook's signing secret, and the digests that only prove an invitation (or its reminder) or token.
    SKIPPED_COLUMNS = %w[secret token token_digest reminder_token_digest search_text].freeze # search_text: the name and numbers again, for search

    def self.available_to?(membership)
      membership.can?("data.export") && membership.can?("stock.view_cost") && !membership.restricted_to_locations?
    end

    def self.tables
      connection = ActiveRecord::Base.connection
      connection.tables.select { |table| connection.column_exists?(table, :organization_id) }.sort - SKIPPED_TABLES
    end

    def initialize(organization)
      @org = organization
      @missing = []
    end

    # Writes the ZIP to path.
    def write(path)
      Zip::OutputStream.open(path) do |zip|
        add(zip, "inventory.xlsx") { |out| out << FullExport.new(@org).xlsx }
        add(zip, "data/organization.csv") { |out| rows(out, Organization.where(id: @org.id), except: %w[stripe_customer_id stripe_subscription_id]) }
        add(zip, "data/members.csv") { |out| members(out) }
        self.class.tables.each { |table| add(zip, "data/#{table}.csv") { |out| rows(out, model(table).where(organization_id: @org.id)) } }
        attachments.each { |attachment| file(zip, attachment) }
        add(zip, "README.txt") { |out| out << readme }
      end
    end

    private

    def add(zip, name)
      zip.put_next_entry(name)
      yield zip
    end

    # Every column but secrets, in batches so a long history doesn't load at once.
    def rows(out, scope, except: [])
      columns = scope.klass.column_names - SKIPPED_COLUMNS - except
      out << CSV.generate_line(columns)
      scope.in_batches(of: 1_000) do |batch|
        batch.order(:id).pluck(*columns).each { |row| out << CSV.generate_line(Array(row).map { |value| cell(value) }) }
      end
    end

    # Who the user ids in the other files are.
    def members(out)
      out << CSV.generate_line(%w[user_id name email role joined_at])
      @org.memberships.includes(:user, :role).order(:id).each do |m|
        out << CSV.generate_line([ m.user_id, m.user.name, m.user.email, m.role.name, m.created_at.iso8601 ].map { |value| cell(value) })
      end
    end

    def cell(value)
      case value
      when Time, ActiveSupport::TimeWithZone, Date then value.iso8601
      when BigDecimal then value.to_s("F")
      when Hash, Array then value.to_json
      else Counts::Report.sanitize(value)
      end
    end

    # A plain model for any table, without the app's callbacks or scopes.
    def model(table)
      Class.new(ActiveRecord::Base) do
        self.table_name = table
        self.inheritance_column = nil
      end
    end

    # The organization's logo, and every file attached to a record in an exported table: item photos and attachments,
    # imported spreadsheets.
    def attachments
      ActiveStorage::Attachment.distinct.pluck(:record_type).flat_map do |type|
        klass = type.safe_constantize
        next [] unless klass.is_a?(Class) && klass < ActiveRecord::Base
        records =
          if klass == Organization then [ @org.id ]
          elsif klass.table_name.in?(self.class.tables) then klass.unscoped.where(organization_id: @org.id).select(:id)
          end
        records ? ActiveStorage::Attachment.where(record_type: type, record_id: records).includes(:blob).order(:id).to_a : []
      end
    end

    def file(zip, attachment)
      table = attachment.record_type.constantize.table_name
      name = "files/#{table}/#{attachment.record_id}-#{attachment.name}-#{attachment.id}-#{attachment.blob.filename.sanitized}"
      add(zip, name) { |out| attachment.blob.download { |chunk| out << chunk } }
    rescue ActiveStorage::FileNotFoundError
      @missing << name
    end

    def readme
      <<~TEXT
        #{Brand.name} export of #{@org.name}, made #{Time.current.utc.iso8601}.

        inventory.xlsx  Your items, stock by location and lot, minimums, serial numbers, locations and stock history,
                        to read in Excel, Numbers or Google Sheets.
        data/           Everything else, one CSV file per kind of record: counts, purchase orders, receipts,
                        check-outs, kits, vendors, people, the audit log and the rest. Columns
                        ending in _id refer to the id column of another file; data/members.csv says who each user_id
                        is. Times are UTC.
        files/          Every photo and file uploaded: files/<kind of record>/<id>-<what it is>-<name>. The id is that
                        record's id in data/<kind of record>.csv.

        Not included: sign-in details, API tokens and webhook signing secrets, and past export files.
      TEXT
        .then { |text| @missing.any? ? "#{text}\nThese files couldn't be read and are missing:\n#{@missing.join("\n")}\n" : text }
    end
  end
end
