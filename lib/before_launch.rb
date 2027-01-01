# frozen_string_literal: true

require "uri"
require_relative "before_launch/version"
require_relative "before_launch/html"

# Names what a visitor, a chat app or a search engine would trip over in the pages of a site, each
# with its line. It reads files and changes nothing, and nothing goes over the network.
#
# {BeforeLaunch.check_folder} reads the folder that becomes the site, such as `_site`, and also
# looks whether every file a page links to is there. The same check for a page that is online
# stands at [launchyay.com/check](https://launchyay.com/check).
#
# @example in a test
#   BeforeLaunch.check_folder("_site").each do |page|
#     assert_empty page.findings.select(&:mend?), page.path
#   end
module BeforeLaunch
  # One thing in a page. `level` is `:mend` (it hurts a launch) or `:look` (somebody has to judge),
  # `line` and `column` count from 1.
  Finding = Struct.new(:level, :what, :line, :column) do
    def mend?
      level == :mend
    end

    def to_s
      "#{line}:#{column}  #{mend? ? "MEND" : "look"}  #{what}"
    end
  end

  # A page of a folder with what was found in it.
  Page = Struct.new(:path, :findings)

  # Folders with the pages of other people
  LEFT_OUT = %w[node_modules bower_components vendor].freeze

  module_function

  # What is found in the text of one page. Links to files aren't looked up.
  # @param html [String]
  # @return [Array<Finding>] in the order of the page
  def check(html)
    Look.new(html).findings
  end

  # Reads one file.
  # @param path [String]
  # @param root [String, nil] the folder that becomes the site: links that begin with `/` count
  #   from there, and without it they aren't looked up
  # @param base [String] what stands in front of every address when the site lives in a folder of
  #   its domain, such as `/blog` (Jekyll calls it `baseurl`)
  # @return [Array<Finding>]
  def check_file(path, root: nil, base: "")
    Look.new(File.binread(path), folder: File.dirname(path), root: root, base: base).findings
  end

  # Reads every `.html` and `.htm` file under `root`, in the order of their names. Hidden folders,
  # `node_modules`, `bower_components` and `vendor` are left out, and links to folders aren't
  # followed.
  # @return [Array<Page>]
  def check_folder(root, base: "")
    raise ArgumentError, "there is no folder #{root}" unless File.directory?(root)

    pages_under(root).map { |path| Page.new(path, check_file(path, root: root, base: base)) }
  end

  # @private
  def pages_under(folder)
    paths = Dir.children(folder).sort.map { |name| File.join(folder, name) }
    folders, files = paths.partition { |path| File.directory?(path) }
    files.grep(/\.html?\z/i) + folders.flat_map do |path|
      name = File.basename(path)
      name.start_with?(".") || LEFT_OUT.include?(name) || File.symlink?(path) ? [] : pages_under(path)
    end
  end

  # Looks at one page.
  # @private
  class Look
    DEFAULT_TITLE = /\A(?:vite(?: app| \+ [\w+ ]+)?|create next app|react app|home(?: ?page)?|untitled(?: document)?|document|index|your awesome title)\z/i
    LOREM = /lorem ipsum/i
    LEFT_OVER = /\b(?:TODO|FIXME)\b/ # "todo" is Spanish for "all", so only the capitals count
    EXAMPLE = /your (?:company|product|tagline) here|john doe|jane doe|acme inc/i
    OWN_COMPUTER = %r{\A(?:https?:)?//(?:localhost|127\.0\.0\.1|0\.0\.0\.0|\[::1\]|[\w.-]+\.(?:test|local|localhost))(?:[:/?#]|\z)|\Afile:}i
    PREVIEW = %r{\A(?:https?:)?//[^/?#]*(?:\.vercel\.app|\.netlify\.app|\.pages\.dev|\.ngrok(?:-free)?\.app|\.ngrok\.io|\.trycloudflare\.com)}i
    FILLED_IN = /\{\{|\{%|<%|\$\{|<\?|\{#/ # a template fills these in, nobody can say with what
    WHOLE = %r{\Ahttps?://}i
    SCHEME = %r{\A(?:[a-z][a-z0-9+.-]*:|//)}i

    # What stands in these isn't read by a visitor.
    SILENT = %w[script style noscript template svg].freeze
    # With one of these a link without an address does something after all.
    SCRIPTED = %w[onclick role @click x-on:click data-toggle data-bs-toggle].freeze

    def initialize(html, folder: nil, root: nil, base: "")
      @html = html.dup.force_encoding(Encoding::UTF_8).scrub
      @folder = folder
      @root = root
      @base = base.chomp("/")
      @found = []
      @tags = []
      @texts = []
      @title = nil
      split
    end

    def findings
      @meta = metas
      whole_page if first("html") && first("head") && !sends_on?
      %w[robots googlebot].each do |name|
        text, at = @meta[name]
        mend(at, "noindex: search engines leave this page out") if text&.downcase&.include?("noindex")
      end
      @tags.each { |tag| addresses(tag) }
      @texts.each { |text| words(text) }
      placed
    end

    private

    def mend(at, what)
      @found << [at, @found.length, :mend, what]
    end

    def look(at, what)
      @found << [at, @found.length, :look, what]
    end

    def first(name)
      @tags.find { |tag| tag.name == name }
    end

    # Sorts the page into the tags and the words that a visitor gets
    def split
      silent = nil
      depth = 0
      in_title = false
      Html.read(@html).each do |part|
        if depth.positive?
          depth += 1 if part.is_a?(Html::Tag) && part.name == silent && !part.closes_itself
          depth -= 1 if part.is_a?(Html::Ending) && part.name == silent
          next
        end
        case part
        when Html::Tag
          if SILENT.include?(part.name) && (Html::RAW.include?(part.name) || !part.closes_itself)
            silent = part.name
            depth = 1
          end
          if part.name == "title" && !@title
            @title = [+"", part.at]
            in_title = true
          end
          @tags << part
        when Html::Ending then in_title = false if part.name == "title"
        when Html::Text
          @title[0] << part.text if in_title
          @texts << part
        end
      end
    end

    def metas
      @tags.select { |tag| tag.name == "meta" }.each_with_object({}) do |tag, all|
        name = (tag.attrs["property"] || tag.attrs["name"]).to_s.downcase
        all[name] ||= [tag.attrs["content"].to_s.strip, tag.at] unless name.empty?
      end
    end

    # A page that sends you on at once is seen by nobody.
    def sends_on?
      @tags.any? { |tag| tag.name == "meta" && tag.attrs["http-equiv"].to_s.casecmp?("refresh") }
    end

    # A layout or a partial has no head of its own: what it lacks may stand somewhere else.
    def whole_page
      head = first("head").at
      none = ["", head]
      title, at = @title || none
      title = title.split.join(" ")
      if title.empty? then mend(at, "no title: the browser tab and the search result show the address")
      elsif title.match?(DEFAULT_TITLE) then mend(at, "the title is still a default: #{title}")
      end

      text, at = @meta["description"] || none
      mend(at, "no meta description: a search engine picks a sentence itself") if text.empty?
      text, at = @meta["viewport"] || none
      mend(at, "no viewport: a phone shows the wide page made small") if text.empty?

      text, at = @meta.values_at("og:image", "og:image:url", "twitter:image").compact.first || none
      if text.empty? then mend(at, "no og:image: a shared link shows no picture")
      elsif !text.match?(FILLED_IN) && !text.match?(WHOLE)
        mend(at, "og:image has to be a whole address, with https: #{text}")
      end

      html = first("html")
      look(html.at, "no lang on <html>: a screen reader guesses the language") if html.attrs["lang"].to_s.empty?
      headings = @tags.select { |tag| tag.name == "h1" }
      if headings.empty? then look(head, "no h1 on this page")
      elsif headings.length > 1 then look(headings[1].at, "#{headings.length} h1 on this page")
      end
    end

    def addresses(tag)
      %w[href src action content].each do |key|
        value = tag.attrs[key].to_s.strip
        next if value.empty? || value.match?(FILLED_IN)

        file = key == "src" || (key == "href" && %w[a link area].include?(tag.name))
        if value.match?(OWN_COMPUTER) then mend(tag.at, "this address works on your own computer only: #{value}")
        elsif key != "content" && value.match?(PREVIEW) then look(tag.at, "an address of a preview or test site: #{value}")
        elsif file && missing?(value) then mend(tag.at, "nothing stands at #{value}")
        end
      end
      if tag.name == "a" && ["", "#"].include?(tag.attrs["href"]&.strip) && SCRIPTED.none? { |key| tag.attrs.key?(key) }
        look(tag.at, "a link that leads nowhere")
      elsif tag.name == "img" && !tag.attrs.key?("alt")
        look(tag.at, 'a picture without alt: write what it shows, or alt="" when it is decoration')
      end
    end

    # Whether an address leads to a file that isn't there. An address of another site, or one from
    # the root when the root isn't known, is never called missing.
    def missing?(address)
      path = address[/\A[^?#]*/]
      return false if !@folder || path.empty? || address.match?(SCHEME)

      path = URI.decode_www_form_component(path.gsub("+", "%2B").gsub(/%(?!\h\h)/, "%25")).scrub
      return false if path.include?("\0")

      if path.start_with?("/")
        # With a base, an address outside of it belongs to another part of the domain
        return false if !@root || !(path == @base || path.start_with?("#{@base}/"))

        target = File.join(@root, path[@base.length..])
      else
        target = File.join(@folder, path)
      end
      target = File.expand_path(target)
      return %w[index.html index.htm].none? { |name| File.exist?(File.join(target, name)) } if File.directory?(target)

      !File.exist?(target) && !File.exist?("#{target}.html") # many hosts show about.html at /about
    end

    def words(text)
      { LOREM => [:mend, "left over"], LEFT_OVER => [:look, "left over"], EXAMPLE => [:look, "words of an example"] }
        .each do |pattern, (level, name)|
          text.text.scan(pattern) do |hit|
            @found << [text.at + Regexp.last_match.pre_match.bytesize, @found.length, level, "#{name}: #{hit}"]
          end
        end
    end

    # In the order of the page, each with its line and letter
    def placed
      line = 1
      start = done = 0
      @found.sort.map do |at, _, level, what|
        between = @html.byteslice(done, at - done)
        line += between.count("\n")
        newline = between.b.rindex("\n")
        start = done + newline + 1 if newline
        done = at
        Finding.new(level, what, line, @html.byteslice(start, at - start).length + 1)
      end
    end
  end
end
