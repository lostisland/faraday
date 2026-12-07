# frozen_string_literal: true

# Adds the "Signature" section to YARD's default `tags` template, see yard/rbs_comments.rb.

# Renders the `@rbs_signature` tags of the object.
def rbs_signature
  erb(:rbs_signature) if object.has_tag?(:rbs_signature)
end

# Escapes a signature for HTML and links the type names that the docs document, such as
# `Response`. Other names, such as `String` or `URI::Generic`, stay as they are.
#
# @param signature [String] an RBS type or method type
# @return [String] HTML
def link_rbs_types(signature)
  h(signature).gsub(/(?<![\w:])(?:::)?[A-Z]\w*(?:::[A-Z]\w*)*/) do |name|
    type = YARD::Registry.resolve(object.namespace, name, true)
    type && !type.is_a?(YARD::CodeObjects::Proxy) ? link_object(type, name) : name
  end
end
