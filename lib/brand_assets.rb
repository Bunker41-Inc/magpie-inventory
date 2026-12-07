require "fileutils"
require "tmpdir"

# Renders every raster brand asset from the SVG masters in
# app/assets/images/brand: favicons, PWA icons and light and dark iOS launch
# images in public/; the email and print logos; and the native apps' icons
# and launch images. Run `bin/rails brand:assets` after changing a master and
# commit the results. Needs rsvg-convert (librsvg) and ImageMagick 7, on a
# development machine only. Store artwork: BrandAssets::Store.
class BrandAssets
  SOURCE = Rails.root.join("app/assets/images/brand")
  PUBLIC = Rails.root.join("public")
  IOS_ASSETS = Rails.root.join("native/ios/Magpie/Resources/Assets.xcassets")
  ANDROID_RES = Rails.root.join("native/android/app/src/main/res")
  TILE = "#ffffff" # the app icon's tile and the light launch screens (ADR-056: no cream)
  NIGHT = "#0a0d12" # dark theme canvas
  PAPER = "#f2f4f7" # light theme canvas, behind the logo in emails
  # Logo colours on dark backgrounds (the --logo-* tokens in application.css).
  DARK_FILLS = { "logo-body" => "#47454d", "logo-teal" => "#0e8a7d", "logo-text" => "#f3f6fa" }.freeze
  CANVAS = 1254 # the app icon's art is drawn on a 1254-unit square
  ICON_RADIUS = 276 # rounded-square corner (22%) for the "any" icons
  MASKABLE_SCALE = 0.7 # keeps the art inside the maskable safe zone (a circle of 40% radius)
  ANDROID_ART_DP = 56 # art square inside the 108dp adaptive icon; keeps it inside the 66dp safe circle
  IOS_LAUNCH_LOGO_PT = 128
  SPLASH_LOGO_SHARE = 0.6 # logo width as a share of the screen's shorter side

  def self.generate(log: $stdout) = new(log).generate

  def initialize(log)
    @log = log
  end

  def generate
    %w[rsvg-convert magick].each { |tool| system("which", tool, out: File::NULL) or raise "#{tool} is required (brew install librsvg imagemagick)" }
    Dir.mktmpdir do |tmp|
      @tmp = tmp
      public_icons
      splash_screens
      documents
      ios
      android
    end
  end

  private

  def public_icons
    write PUBLIC.join("icon.svg"), icon_svg(rounded: true)
    tile = tmp_file("tile.svg", icon_svg(rounded: true))
    square = tmp_file("square.svg", icon_svg(rounded: false))
    render tile, PUBLIC.join("icon.png"), 512
    render tile, PUBLIC.join("icon-192.png"), 192
    render tmp_file("maskable.svg", icon_svg(rounded: false, scale: MASKABLE_SCALE)), PUBLIC.join("icon-maskable.png"), 512, opaque: true
    render square, PUBLIC.join("apple-touch-icon.png"), 180, opaque: true
    sizes = [ 16, 32, 48 ].map { |size| File.join(@tmp, "favicon-#{size}.png").tap { render tile, it, size } }
    magick(*sizes, PUBLIC.join("favicon.ico").to_s)
    @log.puts "public: icon.svg, icon.png, icon-192.png, icon-maskable.png, apple-touch-icon.png, favicon.ico"
  end

  def splash_screens
    dir = PUBLIC.join("splash")
    FileUtils.rm_rf(dir)
    FileUtils.mkdir_p(dir)
    logos = { light: SOURCE.join("logo.svg"), dark: tmp_file("logo-dark.svg", dark_svg("logo.svg")) }
    BrandHelper.splash_images.each do |file, width, height, _media, scheme|
      logo_width = ([ width, height ].min * SPLASH_LOGO_SHARE).round
      logo = File.join(@tmp, "logo-#{scheme}-#{logo_width}.png")
      render logos.fetch(scheme), logo, logo_width unless File.exist?(logo)
      # A flat background and a few logo colours: a 64-colour palette looks
      # identical and is about a sixth of the size.
      magick("-size", "#{width}x#{height}", "xc:#{scheme == :dark ? NIGHT : TILE}", logo, "-gravity", "center", "-composite",
             "-dither", "None", "-colors", "64", *png_options, "PNG8:#{dir.join(file)}")
    end
    @log.puts "public/splash: #{BrandHelper.splash_images.size} launch images (light and dark)"
  end

  # Raster logos for places that can't use SVG: email (on the light canvas,
  # opaque so dark-mode mail apps can't hide the black lettering) and PDFs.
  def documents
    render SOURCE.join("logo.svg"), SOURCE.join("logo-email.png"), 480, background: PAPER
    render SOURCE.join("logo.svg"), SOURCE.join("logo-print.png"), 600, background: "#ffffff"
    @log.puts "app/assets/images/brand: logo-email.png, logo-print.png"
  end

  def ios
    render tmp_file("square.svg", icon_svg(rounded: false)), IOS_ASSETS.join("AppIcon.appiconset/icon-1024.png"), 1024, opaque: true
    dark_mark = tmp_file("mark-dark.svg", dark_svg("mark.svg"))
    [ 2, 3 ].each do |scale|
      render SOURCE.join("mark.svg"), IOS_ASSETS.join("LaunchLogo.imageset", "launch-logo@#{scale}x.png"), IOS_LAUNCH_LOGO_PT * scale
      render dark_mark, IOS_ASSETS.join("LaunchLogo.imageset", "launch-logo-dark@#{scale}x.png"), IOS_LAUNCH_LOGO_PT * scale
    end
    @log.puts "iOS: AppIcon, LaunchLogo (light and dark)"
  end

  def android
    write ANDROID_RES.join("drawable/ic_launcher_foreground.xml"), vector_drawable("mark.svg")
    write ANDROID_RES.join("drawable/ic_launcher_monochrome.xml"), vector_drawable("mark-monochrome.svg", fill: "#FFFFFFFF")
    # Launch screen icon: the launcher art in light mode, the dark-mode
    # colours at night (values-v31/themes.xml).
    write ANDROID_RES.join("drawable/ic_splash.xml"), vector_drawable("mark.svg")
    write ANDROID_RES.join("drawable-night/ic_splash.xml"), vector_drawable("mark.svg", svg: dark_svg("mark.svg"))
    @log.puts "Android: ic_launcher_foreground, ic_launcher_monochrome, ic_splash (light and dark)"
  end

  # The app icon's art on its white tile: a rounded square for browsers and desktops,
  # or a full square for platforms that apply their own mask.
  def icon_svg(rounded:, scale: 1)
    art = paths(File.read(SOURCE.join("mark.svg"))).map { |fill, transform, d| %(<path fill="#{fill}" transform="#{transform}" d="#{d}"/>) }.join
    art = %(<g transform="translate(#{CANVAS / 2} #{CANVAS / 2}) scale(#{scale}) translate(-#{CANVAS / 2} -#{CANVAS / 2})">#{art}</g>) unless scale == 1
    %(<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 #{CANVAS} #{CANVAS}"><rect width="#{CANVAS}" height="#{CANVAS}"#{%( rx="#{ICON_RADIUS}") if rounded} fill="#{TILE}"/>#{art}</svg>\n)
  end

  # Android vector drawable for the adaptive icon's 108dp foreground layer.
  def vector_drawable(source, fill: nil, svg: File.read(SOURCE.join(source)))
    offset = (108 - ANDROID_ART_DP) / 2.0
    scale = (ANDROID_ART_DP.to_f / CANVAS).round(6)
    groups = paths(svg).map do |color, transform, d|
      tx, ty, sx, sy = transform.match(/translate\(([-\d.]+),([-\d.]+)\) scale\(([-\d.]+),([-\d.]+)\)/).captures
      <<~XML.indent(8)
        <group android:translateX="#{tx}" android:translateY="#{ty}" android:scaleX="#{sx}" android:scaleY="#{sy}">
            <path android:fillColor="#{fill || "#FF#{color.delete('#').upcase}"}" android:pathData="#{d}" />
        </group>
      XML
    end
    <<~XML
      <?xml version="1.0" encoding="utf-8"?>
      <!-- Generated by bin/rails brand:assets from app/assets/images/brand/#{source}. Don't edit by hand. -->
      <vector xmlns:android="http://schemas.android.com/apk/res/android"
          android:width="108dp"
          android:height="108dp"
          android:viewportWidth="108"
          android:viewportHeight="108">
          <group android:translateX="#{offset}" android:translateY="#{offset}" android:scaleX="#{scale}" android:scaleY="#{scale}">
      #{groups.join.chomp}
          </group>
      </vector>
    XML
  end

  # [fill, transform, d] for each path of an SVG.
  def paths(svg)
    svg.scan(/<path\b[^>]*>/).map do |tag|
      %w[fill transform d].map { |name| tag[/\s#{name}="([^"]*)"/, 1] }
    end
  end

  # A master recoloured for dark backgrounds.
  def dark_svg(source)
    File.read(SOURCE.join(source)).gsub(/class="(logo-[a-z]+)" fill="#\h{6}"/) do
      DARK_FILLS[$1] ? %(class="#{$1}" fill="#{DARK_FILLS[$1]}") : $&
    end
  end

  def render(svg, out, width, opaque: false, background: (TILE if opaque))
    FileUtils.mkdir_p(File.dirname(out))
    png = File.join(@tmp, "render-#{File.basename(out.to_s)}")
    run "rsvg-convert", "-w", width.to_s, svg.to_s, "-o", png
    flatten = background ? [ "-background", background, "-alpha", "remove", "-alpha", "off" ] : []
    magick(png, *flatten, *png_options, out.to_s)
  end

  def png_options = [ "-strip", "-define", "png:compression-level=9" ]

  def magick(*args) = run("magick", *args)

  def run(*command)
    system(*command, exception: true)
  end

  def tmp_file(name, content)
    File.join(@tmp, name).tap { File.write(it, content) }
  end

  def write(path, content)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, content)
  end
end
