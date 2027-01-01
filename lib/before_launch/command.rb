# frozen_string_literal: true

require_relative "../before_launch"

module BeforeLaunch
  # What the command `before-launch` does.
  # @private
  class Command
    # In how many pages the same thing may stand before it is told once for all of them
    OFTEN = 3

    HELP = <<~TEXT
      Names what visitors, chat apps and search engines would trip over in the pages of a built site.
      It reads files and changes nothing, and nothing goes over the network.

      Usage: before-launch [OPTIONS] PATH..

      PATH is the folder that becomes the site, such as _site or build, or one .html file.

      Options:
        --base PATH  the folder of its domain in which the site lives, such as /blog
        --strict     what somebody has to judge counts as a fault too
        --github     write annotations for GitHub Actions
        --help       this text

      Ends with 0 when there is nothing to mend, 1 when there is, 2 when a path can't be read.
    TEXT

    def initialize(out: $stdout, err: $stderr, base: "")
      @out = out
      @err = err
      @base = base
    end

    # @return [Integer] how the program ends
    def run(args)
      paths = options(args) or return 2
      return @out.puts(HELP) || 0 if @help
      return @err.puts(HELP) || 2 if paths.empty?

      pages = paths.flat_map do |path|
        File.directory?(path) ? BeforeLaunch.check_folder(path, base: @base) : [Page.new(path, BeforeLaunch.check_file(path))]
      end
      @github ? annotate(pages) : tell(pages)
      count(pages)
    rescue SystemCallError => e
      @err.puts(e.message)
      2
    end

    private

    def options(args)
      args = args.dup
      paths = []
      while (arg = args.shift)
        case arg
        when "--strict" then @strict = true
        when "--github" then @github = true
        when "--help", "-h" then @help = true
        when "--base" then @base = args.shift.to_s
        when /\A--/ then return @err.puts("There is no option #{arg}.\n\n#{HELP}")
        else paths << arg
        end
      end
      paths
    end

    def count(pages)
      mend, look = pages.flat_map(&:findings).partition(&:mend?).map(&:length)
      @out.puts("#{pages.length} page#{"s" unless pages.length == 1} read, #{mend} to mend, #{look} to look at.")
      return @err.puts("There is no .html file here. Build the site first?") || 2 if pages.empty?

      mend.positive? || (@strict && look.positive?) ? 1 : 0
    end

    # Page by page. What stands in more than OFTEN pages comes from their layout, so it is told once.
    def tell(pages)
      on = Hash.new { |all, key| all[key] = [] }
      pages.each { |page| page.findings.each { |f| on[[f.level, f.what]] |= [page.path] } }
      pages.each do |page|
        own = page.findings.select { |f| on[[f.level, f.what]].length <= OFTEN }
        @out.puts(page.path, own.map { |f| "  #{f}" }, "") unless own.empty?
      end
      on.select { |_, paths| paths.length > OFTEN }.sort_by { |(level, what), _| [level == :mend ? 0 : 1, what] }
        .each do |(level, what), paths|
          @out.puts("On #{paths.length} pages: #{level == :mend ? "MEND" : "look"}  #{what}", "  such as #{paths.first}", "")
        end
    end

    # https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-commands
    def annotate(pages)
      escape = ->(text) { text.gsub("%", "%25").gsub("\r", "%0D").gsub("\n", "%0A") }
      pages.each do |page|
        file = escape.(page.path).gsub(":", "%3A").gsub(",", "%2C")
        page.findings.each do |f|
          @out.puts("::#{f.mend? ? "error" : "notice"} file=#{file},line=#{f.line},col=#{f.column}::#{escape.(f.what)}")
        end
      end
    end
  end
end
