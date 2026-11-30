# The logo, inlined so its colours follow the theme (the --logo-* tokens in
# application.css), and the PWA launch images. Artwork lives in
# app/assets/images/brand; see design/brand/README.md.
module BrandHelper
  # iOS ignores the web manifest for launch screens. It shows the
  # apple-touch-startup-image whose media query matches the device exactly, or
  # a blank screen. Portrait size in CSS pixels and pixel ratio; each gets a
  # portrait and a landscape image (bin/rails brand:assets renders them).
  SPLASH_SCREENS = [
    [ 440, 956, 3 ],   # iPhone 16 Pro Max, 17 Pro Max
    [ 430, 932, 3 ],   # iPhone 14 Pro Max, 15 Plus, 15 Pro Max, 16 Plus
    [ 428, 926, 3 ],   # iPhone 12 Pro Max, 13 Pro Max, 14 Plus
    [ 420, 912, 3 ],   # iPhone Air
    [ 414, 896, 3 ],   # iPhone XS Max, 11 Pro Max
    [ 414, 896, 2 ],   # iPhone XR, 11
    [ 414, 736, 3 ],   # iPhone 8 Plus
    [ 402, 874, 3 ],   # iPhone 16 Pro, 17, 17 Pro
    [ 393, 852, 3 ],   # iPhone 14 Pro, 15, 15 Pro, 16
    [ 390, 844, 3 ],   # iPhone 12, 13, 14, 16e
    [ 375, 812, 3 ],   # iPhone X, XS, 11 Pro, 12 mini, 13 mini
    [ 375, 667, 2 ],   # iPhone 8, SE (2nd and 3rd generation)
    [ 320, 568, 2 ],   # iPhone SE (1st generation)
    [ 1032, 1376, 2 ], # iPad Pro 13-inch (M4)
    [ 1024, 1366, 2 ], # iPad Pro 12.9-inch, iPad Air 13-inch
    [ 834, 1210, 2 ],  # iPad Pro 11-inch (M4)
    [ 834, 1194, 2 ],  # iPad Pro 11-inch
    [ 834, 1112, 2 ],  # iPad Air 10.5-inch
    [ 820, 1180, 2 ],  # iPad Air 10.9-inch and 11-inch, iPad (10th generation)
    [ 810, 1080, 2 ],  # iPad 10.2-inch
    [ 768, 1024, 2 ],  # iPad mini (5th generation), iPad 9.7-inch
    [ 744, 1133, 2 ]   # iPad mini (6th generation and later)
  ].freeze

  # [file name, pixel width, pixel height, media query, :light or :dark] for
  # every launch image. Light images come first and don't mention the colour
  # scheme; dark ones follow and add (prefers-color-scheme: dark). Apple
  # doesn't document that query for launch images, so if a version of iOS
  # ignores it, the cream image still matches.
  def self.splash_images
    %i[light dark].flat_map do |scheme|
      SPLASH_SCREENS.flat_map do |width, height, ratio|
        { "portrait" => [ width, height ], "landscape" => [ height, width ] }.map do |orientation, (w, h)|
          media = "screen and (device-width: #{width}px) and (device-height: #{height}px) " \
                  "and (-webkit-device-pixel-ratio: #{ratio}) and (orientation: #{orientation})"
          media += " and (prefers-color-scheme: dark)" if scheme == :dark
          [ "apple-splash-#{'dark-' if scheme == :dark}#{w * ratio}-#{h * ratio}.png", w * ratio, h * ratio, media, scheme ]
        end
      end
    end
  end

  def splash_screen_links
    safe_join(BrandHelper.splash_images.map { |file, _, _, media| tag.link(rel: "apple-touch-startup-image", media:, href: "/splash/#{file}") }, "\n")
  end

  # Inline SVG artwork. name: :logo (bird and lettering), :wordmark ("Magpie")
  # or :mark (the bird). Labelled with the product name unless decorative.
  def brand_svg(name, label: Brand.name, decorative: false, **attrs)
    svg = BrandHelper.artwork(name)
    a11y = decorative ? { "aria-hidden" => "true" } : { "role" => "img", "aria-label" => label }
    extra = attrs.merge(a11y).map { |key, value| %( #{ERB::Util.html_escape(key.to_s.dasherize)}="#{ERB::Util.html_escape(value)}") }.join
    svg.sub("<svg", "<svg focusable=\"false\"#{extra}").html_safe # rubocop:disable Rails/OutputSafety -- our own artwork; attributes escaped above
  end

  ARTWORK = %w[logo wordmark mark].freeze

  def self.artwork(name)
    name = name.to_s
    raise ArgumentError, "unknown artwork #{name}" unless ARTWORK.include?(name)
    @artwork ||= {}
    @artwork.delete(name) if Rails.env.development?
    @artwork[name] ||= File.read(Rails.root.join("app/assets/images/brand/#{name}.svg"))
                           .sub(%r{<title>.*?</title>}m, "").gsub(/\n/, "").freeze
  end
end
