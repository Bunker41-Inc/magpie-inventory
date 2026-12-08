require "cgi"

class BrandAssets
  # Store listing artwork in design/store: captioned screenshots for the App
  # Store (iPhone 6.9-inch, iPad 13-inch) and Google Play (phone), the Play
  # feature graphic and the store icons. `bin/rails brand:store` captures the
  # screens first (test/store/capture.rb). Captions are set in Avenir Next,
  # which ships with macOS.
  class Store
    SCREENS = Rails.root.join("tmp/store/screens")
    OUT = Rails.root.join("design/store")
    FONT = "Avenir Next, Avenir, Helvetica Neue, Arial, sans-serif"
    INK = "#0e1116"
    MUTED = "#4a5361"

    # Capture name, caption, supporting line. Every claim is something the
    # app does.
    SLIDES = [
      [ "counting", "Count everything you have, together", "Press +1 for each one you see. Everyone fills one count." ],
      [ "new-codes", "Start before your item list exists", "New barcodes keep their counts until you name them." ],
      [ "review", "Review every difference", "Stock only changes when you approve it." ],
      [ "accuracy", "See how accurate your records are", "Each count records what it found and what it changed." ],
      [ "home", "Start with what needs doing", "Count, move, receive or use stock, and see what needs you." ],
      [ "items", "Every item, in every place", "Categories, barcodes and stock levels by location." ]
    ].freeze

    # Output folder => capture device and canvas. Sizes are ones the stores
    # accept: App Store 6.9-inch iPhone and 13-inch iPad; Google Play phone at
    # 9:16 (Play allows at most 2:1).
    SETS = {
      "app-store/iphone-6.9" => { device: "iphone", width: 1290, height: 2796, caption: 0.2, radius: 0.07 },
      "app-store/ipad-13" => { device: "ipad", width: 2048, height: 2732, caption: 0.17, radius: 0.03 },
      "google-play/phone" => { device: "android", width: 1080, height: 1920, caption: 0.23, radius: 0.07 }
    }.freeze

    def self.generate(log: $stdout) = new(log).generate

    def initialize(log)
      @log = log
    end

    def generate
      raise "No captures in #{SCREENS}: run bin/rails brand:store" unless SCREENS.join("iphone").exist?
      FileUtils.mkdir_p(OUT)
      SETS.each { |folder, spec| screenshots(folder, spec) }
      icons
      feature_graphic
    end

    private

    def screenshots(folder, spec)
      dir = OUT.join(folder)
      FileUtils.rm_rf(dir)
      FileUtils.mkdir_p(dir)
      SLIDES.each_with_index do |(name, title, line), i|
        shot = SCREENS.join(spec[:device], "#{name}.png")
        svg = slide_svg(spec, shot, title, line)
        render svg, dir.join(format("%02d-%s.png", i + 1, name)), spec[:width]
      end
      @log.puts "design/store/#{folder}: #{SLIDES.size} screenshots (#{spec[:width]}x#{spec[:height]})"
    end

    # Cool-grey background, caption on top, the capture below in a rounded frame
    # that runs off the bottom edge.
    def slide_svg(spec, shot, title, line)
      w, h = spec[:width], spec[:height]
      margin = (w * 0.075).round
      title_size = (w * (spec[:device] == "ipad" ? 0.05 : 0.068)).round
      line_size = (title_size * 0.5).round
      titles = wrap(title, title_size, w - 2 * margin)
      top = (h * spec[:caption] - (titles.size * title_size * 1.12 + line_size * 1.6)) / 2 + title_size
      text = titles.each_with_index.map do |t, i|
        %(<text x="#{w / 2}" y="#{(top + i * title_size * 1.12).round}" text-anchor="middle" font-family="#{FONT}" font-weight="700" font-size="#{title_size}" fill="#{INK}">#{CGI.escapeHTML(t)}</text>)
      end
      text << %(<text x="#{w / 2}" y="#{(top + (titles.size - 1) * title_size * 1.12 + line_size * 1.9).round}" text-anchor="middle" font-family="#{FONT}" font-weight="500" font-size="#{line_size}" fill="#{MUTED}">#{CGI.escapeHTML(line)}</text>)

      shot_w, shot_h = png_size(shot)
      frame_w = (w * 0.84).round
      frame_h = (frame_w * shot_h.to_f / shot_w).round
      x = (w - frame_w) / 2
      y = (h * spec[:caption]).round
      r = (frame_w * spec[:radius]).round
      <<~SVG
        <svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="#{w}" height="#{h}" viewBox="0 0 #{w} #{h}">
          <defs>
            <clipPath id="screen"><rect x="#{x}" y="#{y}" width="#{frame_w}" height="#{frame_h}" rx="#{r}"/></clipPath>
            <filter id="shadow" x="-10%" y="-10%" width="120%" height="120%"><feDropShadow dx="0" dy="#{(w * 0.01).round}" stdDeviation="#{(w * 0.02).round}" flood-color="#{INK}" flood-opacity="0.14"/></filter>
          </defs>
          <rect width="#{w}" height="#{h}" fill="#{BrandAssets::PAPER}"/>
          #{text.join("\n  ")}
          <rect x="#{x}" y="#{y}" width="#{frame_w}" height="#{frame_h}" rx="#{r}" fill="#ffffff" filter="url(#shadow)"/>
          <image x="#{x}" y="#{y}" width="#{frame_w}" height="#{frame_h}" xlink:href="#{shot.relative_path_from(SCREENS.parent)}" clip-path="url(#screen)" preserveAspectRatio="xMidYMin slice"/>
          <rect x="#{x}" y="#{y}" width="#{frame_w}" height="#{frame_h}" rx="#{r}" fill="none" stroke="#e3e7ed" stroke-width="#{(w / 600.0).round(1)}"/>
        </svg>
      SVG
    end

    # Google Play's hi-res icon and the App Store icon (the same art Xcode
    # bundles), both full squares: the stores round the corners.
    def icons
      square = BrandAssets::SOURCE.join("app-icon.svg")
      render square, OUT.join("google-play/icon-512.png"), 512, format: "PNG32"
      render square, OUT.join("app-store/icon-1024.png"), 1024
      @log.puts "design/store: google-play/icon-512.png, app-store/icon-1024.png"
    end

    # Google Play's 1024x500 banner: the logo and the tagline.
    def feature_graphic
      w, h = 1024, 500
      logo = File.read(BrandAssets::SOURCE.join("logo.svg"))
      view_box = logo[/viewBox="([^"]+)"/, 1].split.map(&:to_f)
      inner = logo.sub(/\A.*?<svg[^>]*>/m, "").sub(%r{</svg>\s*\z}, "").sub(%r{<title>.*?</title>}m, "")
      logo_w = 360
      scale = logo_w / view_box[2]
      logo_h = view_box[3] * scale
      lines = [ "Count everything", "you have, together." ]
      svg = <<~SVG
        <svg xmlns="http://www.w3.org/2000/svg" width="#{w}" height="#{h}" viewBox="0 0 #{w} #{h}">
          <rect width="#{w}" height="#{h}" fill="#{BrandAssets::PAPER}"/>
          <g transform="translate(76 #{((h - logo_h) / 2).round(2)}) scale(#{scale.round(5)}) translate(#{-view_box[0]} #{-view_box[1]})">#{inner}</g>
          <rect x="482" y="160" width="4" height="180" rx="2" fill="#c9d0da"/>
          #{lines.each_with_index.map { |t, i| %(<text x="524" y="#{224 + i * 52}" font-family="#{FONT}" font-weight="700" font-size="42" fill="#{INK}">#{CGI.escapeHTML(t)}</text>) }.join("\n  ")}
          <text x="524" y="#{224 + lines.size * 52 + 4}" font-family="#{FONT}" font-weight="500" font-size="22" fill="#{MUTED}">Stocktakes for teams, on any device.</text>
        </svg>
      SVG
      render svg, OUT.join("google-play/feature-graphic.png"), w
      @log.puts "design/store: google-play/feature-graphic.png (1024x500)"
    end

    # Word wrap using Avenir Next Bold's average character width, balanced so
    # the last line isn't a single short word.
    def wrap(text, size, width)
      max = (width / (size * 0.56)).floor
      words = text.split
      return [ text ] if text.size <= max
      splits = (1...words.size).map { |i| [ words[0...i].join(" "), words[i..].join(" ") ] }
      fitting = splits.select { |a, b| a.size <= max && b.size <= max }
      return fitting.min_by { |a, b| [ a.size, b.size ].max } if fitting.any?
      greedy(words, max)
    end

    def greedy(words, max)
      words.each_with_object([ +"" ]) do |word, lines|
        if lines.last.empty? then lines.last << word
        elsif lines.last.size + 1 + word.size <= max then lines.last << " " << word
        else lines << word.dup
        end
      end
    end

    def png_size(path) = File.binread(path, 24, 0).unpack("x16NN")

    # Flat RGB (the App Store rejects images with an alpha channel) unless a
    # format is given.
    def render(svg, out, width, format: nil)
      FileUtils.mkdir_p(File.dirname(out))
      source = svg.is_a?(Pathname) ? svg.to_s : SCREENS.parent.join("slide.svg").tap { File.write(it, svg) }.to_s
      png = SCREENS.parent.join("render.png").to_s
      system("rsvg-convert", "-w", width.to_s, source, "-o", png, exception: true)
      flatten = format ? [] : [ "-background", BrandAssets::TILE, "-alpha", "remove", "-alpha", "off" ]
      system("magick", png, *flatten, "-strip", "-define", "png:compression-level=9", "#{format ? "#{format}:" : ''}#{out}", exception: true)
    end
  end
end
