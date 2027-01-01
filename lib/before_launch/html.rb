# frozen_string_literal: true

require "strscan"

module BeforeLaunch
  # A small reader of HTML: tags with their attributes, and text, each with the byte at which it
  # stands. It forgives broken HTML, as a browser does.
  # @private
  module Html
    Tag = Struct.new(:name, :attrs, :at, :closes_itself)
    Ending = Struct.new(:name, :at)
    Text = Struct.new(:text, :at)

    # What stands in these isn't HTML, up to their own end tag.
    RAW = %w[script style title textarea].freeze
    SIGNS = {
      "&quot;" => '"', "&#34;" => '"', "&#39;" => "'", "&#x27;" => "'", "&#x2F;" => "/", "&#47;" => "/",
      "&lt;" => "<", "&gt;" => ">", "&amp;" => "&"
    }.freeze

    module_function

    # @param html [String] in UTF-8, without broken bytes
    # @return [Array<Tag, Ending, Text>]
    def read(html)
      s = StringScanner.new(html)
      parts = []
      until s.eos?
        at = s.pos
        if s.skip(/<!--/) then s.skip_until(/-->/) || s.terminate
        elsif s.skip(/<[!?]/) then s.skip_until(/>/) || s.terminate
        elsif s.scan(%r{</([a-z][^\s/>]*)}i)
          parts << Ending.new(s[1].downcase, at)
          s.skip_until(/>/) || s.terminate
        elsif s.check(/<[a-z]/i)
          tag = start_tag(s) or break
          parts << tag
          raw(s, tag.name, parts) if RAW.include?(tag.name)
        else # a lone "<" is text, so the search for the next one begins behind it
          parts << Text.new(s.scan(/.[^<]*/m), at)
        end
      end
      parts
    end

    def raw(scanner, name, parts)
      at = scanner.pos
      text = scanner.scan_until(%r{(?=</#{name})}i) || scanner.rest
      scanner.terminate if scanner.pos == at && !text.empty?
      parts << Text.new(text, at) unless text.empty?
    end

    # nil when the tag never ends
    def start_tag(scanner)
      tag = Tag.new(nil, {}, scanner.pos, false)
      scanner.skip(/</)
      tag.name = scanner.scan(%r{[^\s/>]+}).downcase
      loop do
        tag.closes_itself = scanner.matched.end_with?("/") if scanner.skip(%r{[\s/]+})
        return if scanner.eos?
        return tag if scanner.skip(/>/)

        tag.closes_itself = false
        key = scanner.scan(%r{.[^\s=>/]*}m).downcase
        value = ""
        if scanner.skip(/\s*=\s*/)
          value = scanner.scan(/"[^"]*"|'[^']*'/)&.slice(1..-2)
          return if value.nil? && scanner.check(/["']/)

          value ||= scanner.scan(/[^\s>]*/)
        end
        # The first of two attributes with one name counts
        tag.attrs[key] ||= value.gsub(/&(?:quot|lt|gt|amp|#3[49]|#47|#x2[7F]);/, SIGNS)
      end
    end
  end
end
