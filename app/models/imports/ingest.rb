module Imports
  # Upload step: read the file, store raw rows, guess the column mapping.
  module Ingest
    module_function

    def call(organization:, user:, file:)
      raise Reader::Error, "Choose a file to import" unless file
      raise Reader::Error, "Files must be smaller than 20 MB" if file.size > Import::MAX_FILE_SIZE
      headers, rows = Reader.read(file, filename: file.original_filename)
      raise Reader::Error, "That's more than #{Import::MAX_ROWS} rows — split the file and import it in parts" if rows.size > Import::MAX_ROWS
      raise Reader::Error, "There are no rows below the header" if rows.empty?

      source = if Fields.sortly?(headers) then "sortly"
      elsif Fields.trakr?(headers) then "trakr"
      else "generic"
      end
      import = organization.imports.create!(
        user:, filename: file.original_filename.to_s.first(200), headers:, source:, row_count: rows.size,
        mapping: Fields.auto_map(headers, custom_fields: organization.custom_field_definitions.active),
        options: { "match_by" => "sku", "update_existing" => false, "update_quantities" => false,
                   "default_location_id" => organization.main_location&.id }
      )
      file.rewind
      import.file.attach(file)
      now = Time.current
      rows.each_slice(1000).with_index do |slice, batch|
        ImportRow.insert_all(slice.each_with_index.map { |data, i| { organization_id: organization.id, import_id: import.id, row_number: batch * 1000 + i + 2, data:, created_at: now, updated_at: now } })
      end
      import
    end
  end
end
