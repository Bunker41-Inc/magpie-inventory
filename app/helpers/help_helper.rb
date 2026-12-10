# The help guides (ADR-039): a guide's Markdown with its screenshots, links
# that stay inside the organization, and the guide's table of contents.
module HelpHelper
  SHOTS_DIR = Rails.root.join("app/assets/images/help")
  SIZES = Concurrent::Map.new

  # A guide as Markdown with full addresses, for AI assistants and other tools (ADR-084).
  def help_markdown(article)
    article.markdown(image: ->(name) { image_url("help/#{name}.webp") }, link: ->(path) { "#{request.base_url}#{path}" })
  end

  def help_document(article)
    article.document(figure: method(:help_figure), href: ->(path) { "#{request.script_name}#{path}" })
  end

  # A real screenshot (app/assets/images/help, script/help_screenshots.rb) in
  # the public site's frames: a phone for "-phone" shots, otherwise a window.
  # It follows the reader's theme when there's a dark capture (name-dark.webp),
  # and opens larger in a dialog (lightbox controller), or as the image without JS.
  def help_figure(name, alt, caption)
    light = SHOTS_DIR.join("#{name}.webp")
    return missing_help_figure(name) unless light.exist?
    phone = name.end_with?("-phone")
    dark = SHOTS_DIR.join("#{name}-dark.webp").exist? ? "help/#{name}-dark.webp" : nil
    theme = theme_attribute
    src = theme == "dark" && dark ? dark : "help/#{name}.webp"
    width, height = help_shot_size(light)
    image = image_tag(src, alt:, width:, height:, loading: "lazy", decoding: "async", class: "block w-full h-auto")
    image = tag.picture(tag.source(srcset: image_path(dark), media: "(prefers-color-scheme: dark)") + image) if dark && theme.nil?
    frame = phone ? image : safe_join([ tag.span(tag.span + tag.span + tag.span, class: "shot-bar", aria: { hidden: true }), image ])
    link = link_to(image_path(src), class: class_names("guide-shot block", phone ? "shot-phone" : "shot-window"),
                   data: { action: "lightbox#open" }) { safe_join([ tag.span("Enlarge screenshot: ", class: "sr-only"), frame ]) }
    # Captured at twice the size it's shown in the app, so a small crop isn't blown up past life size.
    tag.figure(safe_join([ link, (tag.figcaption(caption) if caption.present?) ].compact),
               class: class_names("guide-figure", phone ? "guide-figure-phone" : "guide-figure-window"),
               style: ("max-width: #{width / 2}px" if width && !phone && width < 1600))
  end

  # Inside an organization, help sits in the app's layout, which has its own margins.
  def help_in_app? = tenant_request? && user_signed_in?

  private

  def missing_help_figure(name)
    return "".html_safe if Rails.env.production?
    tag.p("Screenshot “#{name}” hasn't been captured yet (script/help_screenshots.rb).", class: "guide-missing")
  end

  # Width and height from the WebP header, so the page doesn't jump as screenshots load.
  def help_shot_size(path)
    key = [ path.to_s, File.mtime(path).to_i ]
    SIZES.fetch(key) do
      head = File.binread(path, 30).to_s
      size = case head[12, 4]
      when "VP8 " then head[26, 4].unpack("vv").map { |n| n & 0x3fff }
      when "VP8L" then bits = head[21, 4].unpack1("V"); [ (bits & 0x3fff) + 1, ((bits >> 14) & 0x3fff) + 1 ]
      when "VP8X" then [ "#{head[24, 3]}\0".unpack1("V") + 1, "#{head[27, 3]}\0".unpack1("V") + 1 ]
      end
      size ? SIZES[key] = size : [ nil, nil ] # a file being written isn't remembered
    end
  end
end
