# All PDFs use a bundled UTF-8 font (DejaVu Sans, vendor/fonts) so item names
# in any language, symbols and currency signs render correctly. Prawn's
# built-in fonts only cover Windows-1252.
module PdfDocument
  FONT_DIR = Rails.root.join("vendor/fonts")
  # Rendered from app/assets/images/brand/logo.svg by bin/rails brand:assets.
  LOGO = Rails.root.join("app/assets/images/brand/logo-print.png")
  LOGO_ASPECT = 630.0 / 1754 # height / width of logo.svg

  module_function

  def new(**options)
    Prawn::Document.new(**options).tap do |pdf|
      pdf.font_families.update("DejaVu" => { normal: FONT_DIR.join("DejaVuSans.ttf").to_s, bold: FONT_DIR.join("DejaVuSans-Bold.ttf").to_s,
                                             italic: FONT_DIR.join("DejaVuSans.ttf").to_s, bold_italic: FONT_DIR.join("DejaVuSans-Bold.ttf").to_s })
      pdf.font "DejaVu"
    end
  end

  # The organization's logo as PNG data for Prawn, or nil when it has none or it
  # can't be read: a logo never stops a document from rendering.
  def organization_logo(organization)
    return unless organization.logo.attached?
    StringIO.new(organization.logo.variant(:print).processed.download)
  rescue ActiveStorage::Error, Vips::Error => e
    Rails.logger.warn("PDF: skipped the logo of organization #{organization.id} (#{e.class})")
    nil
  end

  # A document header: the block's text on the left and, top right, the
  # organization's logo when it has one, otherwise Magpie's (or nothing, with
  # brand: false). The cursor ends below whichever is taller.
  def header(pdf, organization:, brand: true, brand_width: 84, logo_box: [ 150, 56 ])
    top = pdf.cursor
    if (logo = organization_logo(organization))
      box_width, box_height = logo_box
      info = nil
      pdf.bounding_box([ pdf.bounds.right - box_width, top ], width: box_width, height: box_height) do
        info = pdf.image logo, fit: logo_box, position: :right
      end
      width, height = info.scaled_width, info.scaled_height
    elsif brand
      pdf.image LOGO.to_s, at: [ pdf.bounds.right - brand_width, top ], width: brand_width
      width, height = brand_width, brand_width * LOGO_ASPECT
    else
      width = height = 0
    end
    pdf.bounding_box([ 0, top ], width: pdf.bounds.width - (width.zero? ? 0 : width + 18)) { yield }
    pdf.move_cursor_to [ pdf.cursor, top - height ].min
  end
end
