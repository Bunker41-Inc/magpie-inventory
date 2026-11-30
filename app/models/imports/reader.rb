require "csv"

module Imports
  # Reads CSV (comma/semicolon/tab, UTF-8 with or without BOM, Windows-1252
  # fallback) or XLSX into a header row and data rows of strings.
  module Reader
    class Error < StandardError; end

    module_function

    def read(io, filename:)
      ext = File.extname(filename.to_s).downcase
      rows = case ext
      when ".csv", ".txt" then read_csv(io.read)
      when ".xlsx" then read_xlsx(io)
      else raise Error, "Upload a .csv or .xlsx file"
      end
      rows = rows.map { |r| Array(r).map { |v| cell(v) } }.reject { |r| r.all?(&:blank?) }
      raise Error, "The file is empty" if rows.empty?
      [ rows.first, rows.drop(1) ]
    end

    def read_csv(raw)
      text = raw.dup.force_encoding("UTF-8").delete_prefix("﻿")
      text = raw.dup.force_encoding("Windows-1252").encode("UTF-8") unless text.valid_encoding?
      separator = [ ",", ";", "\t" ].max_by { |s| text.lines.first.to_s.count(s) }
      CSV.parse(text, col_sep: separator, liberal_parsing: true)
    rescue CSV::MalformedCSVError => e
      raise Error, "This CSV couldn't be read (#{e.message})"
    end

    def read_xlsx(io)
      Tempfile.create([ "import", ".xlsx" ], binmode: true) do |tmp|
        tmp.write(io.read)
        tmp.flush
        sheet = Roo::Excelx.new(tmp.path).sheet(0)
        (sheet.first_row..(sheet.last_row || 0)).map { |i| sheet.row(i) }
      end
    rescue Zip::Error, ArgumentError => e
      raise Error, "This Excel file couldn't be read (#{e.message})"
    end

    def cell(value)
      case value
      when nil then ""
      when Float then value == value.floor ? value.to_i.to_s : value.to_s
      when Date, Time then value.to_date.iso8601
      else value.to_s.strip
      end
    end
  end
end
