module Barcodes
  module Qr
    module_function

    def matrix(text, level: :m) = RQRCode::QRCode.new(text.to_s, level:).modules

    def svg(text, size: 160)
      RQRCode::QRCode.new(text.to_s, level: :m).as_svg(module_size: 4, standalone: true, use_path: true, viewbox: true, svg_attributes: { width: size, height: size })
    end
  end
end
