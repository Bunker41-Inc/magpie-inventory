module Imports
  # Upload step: read the file, store raw rows, guess the column mapping. A sales import (ADR-068) guesses the
  # columns of a till's items-sold report instead, and starts on the uploader's main place as where they sold.
  module Ingest
    module_function

    def call(organization:, user:, file:, kind: "items")
      raise Reader::Error, "Choose a file to import" unless file
      raise Reader::Error, "Files must be smaller than 20 MB" if file.size > Import::MAX_FILE_SIZE
      headers, rows = Reader.read(file, filename: file.original_filename)
      raise Reader::Error, "That's more than #{Import::MAX_ROWS} rows — split the file and import it in parts" if rows.size > Import::MAX_ROWS
      raise Reader::Error, "There are no rows below the header" if rows.empty?

      sales = kind == "sales"
      source = if sales then "generic"
      elsif Fields.sortly?(headers) then "sortly"
      elsif Fields.trakr?(headers) then "trakr"
      else "generic"
      end
      import = organization.imports.create!(
        user:, kind:, filename: file.original_filename.to_s.first(200), headers:, source:, row_count: rows.size, checksum: checksum(file),
        mapping: sales ? Sales::Parse.auto_map(headers) : guess_columns(organization, headers, rows),
        options: if sales then { "default_location_id" => organization.main_location(user.membership_for(organization).visible_locations)&.id }
                 else { "match_by" => "sku", "update_existing" => false, "update_quantities" => false, "packs_from_units" => true,
                        "default_location_id" => organization.main_location&.id }
                 end
      )
      file.rewind
      import.file.attach(file)
      now = Time.current
      rows.each_slice(1000).with_index do |slice, batch|
        ImportRow.insert_all(slice.each_with_index.map { |data, i| { organization_id: organization.id, import_id: import.id, row_number: batch * 1000 + i + 2, data:, created_at: now, updated_at: now } })
      end
      import
    end

    # From the headers, and from what the first rows hold: the organization's place names make a Location column.
    def guess_columns(organization, headers, rows)
      Fields.auto_map(headers, custom_fields: organization.custom_field_definitions.active.ordered.to_a, rows: rows.first(200),
                               place_names: organization.locations.active.distinct.pluck(:name))
    end

    # The same file uploaded again is recognized by this (Sales::Lines#already_taken).
    def checksum(file)
      file.respond_to?(:path) && file.path ? Digest::SHA256.file(file.path).hexdigest : Digest::SHA256.hexdigest(file.tap(&:rewind).read.tap { file.rewind })
    end
  end
end
