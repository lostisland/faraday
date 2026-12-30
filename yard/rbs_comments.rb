# frozen_string_literal: true

# YARD reads `.yardopts` more than once, and runs `--load` each time.
return if defined?(YardRbsComments)

begin
  require 'rbs'
rescue LoadError
  # Without the rbs gem, the docs show the signatures, but the tags don't get their types.
end
require_relative 'rbs_comments/yard_types'
require_relative 'rbs_comments/type_tags'
require_relative 'rbs_comments/sig_file'

# Renders the RBS comments of lib/ (the type signatures that Sorbet reads) in the YARD docs.
# `.yardopts` loads this file with `--load`, so `yard doc` and `yard-junk` use it.
#
# YARD reads a `#:` signature, and its `#|` continuation lines, as part of the docstring: without
# this file every annotated method shows a stray `: (String url) -> Response` paragraph. Here the
# signature leaves the description and becomes an `@rbs_signature` tag, which
# `yard/templates/default/tags` renders as a "Signature" section, with links to the documented
# types. Sorbet's `@requires_ancestor:` annotation is removed too.
#
# The types of the signature also go to the `@param`, `@yield`, `@yieldparam`, `@yieldreturn`
# and `@return` tags (see TypeTags), so a doc comment gives the descriptions only:
# `@param url The base URL.`, without `[String, nil]`.
module YardRbsComments
  # A `#: Type` line, once YARD has removed the `#`.
  SIGNATURE = /\A:(?:\s|\z)/

  # A `#| ...` line that continues the signature above it.
  CONTINUATION = /\A\|/

  # Annotations for Sorbet that mean nothing to a reader of the docs.
  SORBET_ONLY = /\A@requires_ancestor:/

  module_function

  # Splits the lines of a docstring into its text and its signatures.
  #
  # @param lines [Array<String>] the lines of a docstring, without the `#`
  # @return [Array(Array<String>, Array<String>)] the other lines, and one String per signature
  def split(lines)
    text = []
    signatures = []
    continued = false
    lines.each do |line|
      if line.match?(SIGNATURE)
        signatures << strip_marker(line)
        continued = true
      elsif continued && line.match?(CONTINUATION)
        signatures[-1] = "#{signatures[-1]}\n#{strip_marker(line)}"
      else
        continued = false
        text << line unless line.match?(SORBET_ONLY)
      end
    end
    [text, signatures]
  end

  # Removes the `:` or `|` and the space after it: `| ) -> Response` is `) -> Response`.
  #
  # @param line [String]
  # @return [String]
  def strip_marker(line)
    line[1..].delete_prefix(' ').rstrip
  end

  # Moves the signatures of each docstring into `@rbs_signature` tags.
  module DocstringParser
    # @param content [String, Array<String>, nil]
    # @return [String] the text of the docstring
    def parse_content(content)
      lines = content.is_a?(String) ? content.split(/\r?\n/) : content
      return super unless lines&.any? { |line| line.match?(SIGNATURE) || line.match?(SORBET_ONLY) }

      text, signatures = YardRbsComments.split(lines)
      signatures.each { |signature| tags << YARD::Tags::Tag.new(:rbs_signature, signature) }
      super(text)
    end
  end

  # Extends the support for `#:` comments of YARD 0.9.48 and later. YARD takes them out of the
  # docstring and makes tags from them, but doesn't know the `#|` lines that continue a signature:
  # this joins them to their `#:` line. It also keeps the signatures for the `@rbs_signature` tags.
  module InlineSignatures
    # @return [Array<String>] the signatures of the docstring being registered
    attr_reader :rbs_signatures

    # @return [void]
    def register_docstring(object, docstring = statement.comments, stmt = statement)
      lines = docstring.is_a?(String) ? docstring.split(/\r?\n/) : docstring
      if lines
        text, @rbs_signatures = YardRbsComments.split(lines)
        docstring = text + @rbs_signatures.map { |signature| ": #{signature.gsub(/\s*\n\s*/, ' ')}" }
      end
      super
    ensure
      @rbs_signatures = nil
    end

    private

    # With the rbs gem, TypeTags has made the tags. YARD would add tags that say nothing, such as
    # `@yieldparam arg0`, and a second `@param` for a keyword (`strict_mode:`).
    def apply_signature_tags(object, name, signatures, *)
      super unless defined?(RBS::Parser) && signatures.one?
    end
  end
end

YARD::Tags::Library.define_tag('Signature', :rbs_signature)
YARD::Tags::Library.visible_tags.place(:rbs_signature).before(:example)
YARD::DocstringParser.prepend(YardRbsComments::DocstringParser)
if defined?(YARD::Handlers::Ruby::InlineRBSHandlerMethods)
  YARD::Handlers::Ruby::InlineRBSHandlerMethods.prepend(YardRbsComments::InlineSignatures)
end
YARD::DocstringParser.after_parse do |parser|
  if parser.handler.respond_to?(:rbs_signatures)
    parser.handler.rbs_signatures&.each { |text| parser.tags << YARD::Tags::Tag.new(:rbs_signature, text) }
  end
  next unless defined?(RBS::Parser)

  signatures = parser.tags.select { |tag| tag.tag_name == 'rbs_signature' }
  object = parser.object
  if signatures.empty? && object.is_a?(YARD::CodeObjects::MethodObject)
    # A method without a `#:` comment (one that takes `...`) gets its signature from sig/faraday.rbs.
    signature = YardRbsComments::SigFile.signature(object.path)
    signatures << YARD::Tags::Tag.new(:rbs_signature, signature) if signature
    parser.tags.concat(signatures)
  end
  # Several `#:` lines would be overloads, which Sorbet doesn't allow in `.rb` files.
  YardRbsComments::TypeTags.new(parser, signatures.first.text).apply if signatures.size == 1
end
YARD::Templates::Engine.register_template_path(File.expand_path('templates', __dir__))
