# typed: true
# frozen_string_literal: true

module Faraday
  module Utils
    # A case-insensitive Hash that preserves the original case of a header
    # when set.
    #
    # Adapted from Rack::Utils::HeaderHash
    #: [K = String, V = untyped]
    class Headers < ::Hash
      #: (untyped value) -> instance
      def self.from(value)
        new(value)
      end

      #: -> instance
      def self.allocate
        new_self = super
        new_self.initialize_names
        new_self
      end

      #: (?untyped hash) -> void
      def initialize(hash = nil)
        super()
        @names = {}
        @raw_values = nil
        update(hash || {})
      end

      #: -> void
      def initialize_names
        @names = {}
        @raw_values = nil
      end

      # on dup/clone, we need to duplicate @names hash
      #: (Headers other) -> void
      def initialize_copy(other)
        super
        @names = other.names.dup
        @raw_values = other.raw_values&.transform_values(&:dup)
      end

      # need to synchronize concurrent writes to the shared KeyMap
      keymap_mutex = Mutex.new

      # symbol -> string mapper + cache
      KeyMap = Hash.new do |map, key|
        # @type var key: untyped
        next key if key.respond_to?(:to_str)

        value = key.to_s.split('_') # user_agent: %w(user agent)
                   .each(&:capitalize!) # => %w(User Agent)
                   .join('-') # => "User-Agent"
        keymap_mutex.synchronize { map[key] = value }
      end #: Hash[untyped, untyped]
      KeyMap[:etag] = 'ETag'

      #: (Object key) -> untyped
      def [](key)
        key = KeyMap[key]
        super || super(@names[key.downcase])
      end

      #: (Object key, untyped val) -> untyped
      def []=(key, val)
        key = KeyMap[key]
        key = (@names[key.downcase] ||= key)
        if val.respond_to?(:to_ary)
          # join multiple values with a comma, but keep them as separate values too
          values = val.to_ary.map(&:to_s)
          val = values.join(', ')
          if values.size == 1
            delete_raw_values(key)
          else
            (@raw_values ||= {})[key] = values
          end
        else
          delete_raw_values(key)
        end
        super
      end

      # Like +[]=+, with its return value (+self[key] = val+ would return +val+).
      #: (Object key, untyped val) -> untyped
      def store(key, val)
        self.[]=(key, val)
      end

      # No comment signature: Sorbet cannot read one for a method that forwards its arguments
      # with +...+ (error 3552). The alternative, +fetch(key, *args, &block)+ with a bare +super+,
      # allocates one more Array per call, and this is a hot path. Users get the signature of
      # rbi/faraday.rbi.
      def fetch(key, ...)
        key = stored_key(key)
        super
      end

      # The optional block is forwarded to Hash#delete by +super(name)+. It is not named in the
      # call, because Sorbet rejects an explicit +&block+ there (error 7002: the block is
      # nilable, and the overloads of Hash#delete take a block).
      #: (Object key) ?{ (String key) -> untyped } -> untyped
      def delete(key, &_block)
        key = KeyMap[key]
        name = @names[key.downcase]
        return unless name

        @names.delete name.downcase
        delete_raw_values(name)
        super(name)
      end

      #: -> self
      def clear
        @names.clear
        @raw_values = nil
        super
        self
      end

      #: -> [untyped, untyped]?
      def shift = rebuilding_names { super }

      #: -> self?
      def compact! = rebuilding_names { super }

      #: -> self
      def rehash = rebuilding_names { super }

      # Without a block these return an enumerator that calls back into the
      # method once iterated, so the index only needs rebuilding in that call.
      #
      # No comment signature: Sorbet's signatures of these Hash methods require a block, so it
      # cannot follow the call to +super+ without one. Users get the signatures of rbi/faraday.rbi.
      def delete_if(&block) = block_given? ? rebuilding_names { super } : super
      def keep_if(&block) = block_given? ? rebuilding_names { super } : super
      def reject!(&block) = block_given? ? rebuilding_names { super } : super
      def select!(&block) = block_given? ? rebuilding_names { super } : super
      alias filter! select!

      # A mapping hash is a valid alternative to a block.
      #: (*untyped args) ?{ (untyped key) -> untyped } -> untyped
      def transform_keys!(*args, &block)
        return super if args.empty? && !block
        return rebuilding_names { super } if @raw_values.nil? || @raw_values.empty?

        old_keys = keys
        old_raw = @raw_values.transform_values(&:dup)
        renames = {}
        begin
          if block
            # @type var wrapper: ^(String) -> String
            wrapper = proc do |key|
              new_key = yield(key)
              renames[key] = new_key
              new_key
            end
            rebuilding_names do
              if args.empty?
                super(&wrapper)
              else
                super(args[0], &wrapper)
              end
            end
          else
            rebuilding_names { super(full_key_mapping(old_keys, args.first, renames)) }
          end
        ensure
          remap_raw_values(old_keys, old_raw, renames)
        end
      end

      #: (Object key, *untyped rest) -> untyped
      def dig(key, *rest)
        key = stored_key(key)
        super
      end

      #: (*Object keys) -> Array[untyped]
      def values_at(*keys)
        keys = keys.map { |key| stored_key(key) }
        super
      end

      #: (*Object keys) ?{ (String key) -> untyped } -> Array[untyped]
      def fetch_values(*keys, &block)
        keys = keys.map { |key| stored_key(key) }
        super
      end

      #: (*Object keys) -> Hash[String, untyped]
      def slice(*keys) # steep:ignore MethodBodyTypeMismatch
        keys = keys.map { |key| stored_key(key) }
        super
      end

      #: (*Object keys) -> Hash[String, untyped]
      def except(*keys)
        keys = keys.map { |key| stored_key(key) }
        super
      end

      #: (Object key) -> Array[untyped]?
      def assoc(key)
        key = stored_key(key)
        super
      end

      #: (Object key) -> bool
      def include?(key)
        @names.include? KeyMap[key].downcase
      end

      #: (Object key) -> bool
      def has_key?(key) # rubocop:disable Naming/PredicatePrefix
        include?(key)
      end

      #: (Object key) -> bool
      def member?(key)
        include?(key)
      end

      #: (Object key) -> bool
      def key?(key)
        include?(key)
      end

      # Compares header names case-insensitively, as HTTP does, and header
      # values exactly. Plain Hash keys, including symbols such as
      # +:content_type+, are normalized the same way as when they are set.
      #
      # @param other [Hash] the headers to compare with
      # @return true if both hold the same header names, ignoring
      #   case, with equal values
      #: (untyped other) -> bool
      def equivalent?(other)
        other = self.class.from(other) unless other.is_a?(Headers)
        size == other.size && all? { |key, value| other.include?(key) && other[key] == value }
      end

      # Returns every value of the named header separately, in order.
      #
      # Values repeated in raw headers passed to #parse, or given as an Array
      # to #[]=, #initialize or #merge!, are kept as separate entries. #[] still
      # returns them joined with ", " for backward compatibility.
      #
      # @param key the header name, as a String or a Symbol
      # @return the header's values, or an empty Array if it is not set
      #: (Object key) -> Array[untyped]
      def get_all(key)
        values = raw_values_for(key)
        return values.dup if values

        key?(key) ? [self[key]] : []
      end

      #: (untyped other) -> self
      def merge!(other)
        return self if other.equal?(self)

        if other.is_a?(Headers)
          other.each do |k, v|
            values = other.raw_values_for(k)
            self[k] = v
            (@raw_values ||= {})[stored_key(k)] = values.dup if values
          end
        else
          other.each { |k, v| self[k] = v }
        end
        self
      end

      #: (untyped other) -> self
      def update(other)
        merge!(other)
      end

      #: (untyped other) -> self
      def merge(other)
        hash = dup
        hash.merge! other
      end

      #: (untyped other) -> self
      def replace(other)
        clear
        @names.clear
        update other
        self
      end

      #: -> Hash[untyped, untyped]
      def to_hash
        {}.update(self)
      end

      #: (String? header_string) -> void
      def parse(header_string)
        return unless header_string && !header_string.empty?

        headers = header_string.split("\r\n")

        # Find the last set of response headers.
        start_index = headers.rindex { |x| x.start_with?('HTTP/') } || 0
        # Not nil: +start_index+ is an index of +headers+, or 0.
        # @type var last_response: Array[String]
        last_response = headers.slice(start_index, headers.size)

        last_response
          .tap { |a| a.shift if a.first.start_with?('HTTP/') }
          .map { |h| h.split(/:\s*/, 2) } # split key and value
          .reject { |p| p[0].nil? } # ignore blank lines
          .each { |key, value| add_parsed(key, value) }
      end

      protected

      #: Hash[String, untyped]
      attr_reader :names

      # The separate values of headers that came from repeated lines or Arrays,
      # keyed by the stored header name. Nil until one of those occurs.
      # @api private
      #: Hash[String, Array[String]]?
      attr_reader :raw_values

      # @api private
      #: (Object key) -> Array[String]?
      def raw_values_for(key)
        name = @names[KeyMap[key].downcase]
        return unless name

        @raw_values&.[](name)
      end

      private

      #: (String key) -> void
      def delete_raw_values(key)
        return unless @raw_values

        @raw_values.delete(key)
        @raw_values = nil if @raw_values.empty?
      end

      #: (Array[untyped] keys, untyped mapping, Hash[untyped, untyped] renames) -> Hash[untyped, untyped]
      def full_key_mapping(keys, mapping, renames)
        keys.to_h do |key|
          new_key = mapping.fetch(key, key)
          renames[key] = new_key
          [key, new_key]
        end
      end

      #: (Array[untyped] old_keys, Hash[String, Array[String]] old_raw, Hash[untyped, untyped] renames) -> void
      def remap_raw_values(old_keys, old_raw, renames)
        new_raw = {}
        old_keys.each do |name|
          new_name = renames.fetch(name, name)
          if (values = old_raw[name])
            new_raw[new_name] = values
          else
            new_raw.delete(new_name)
          end
        end
        new_raw.select! { |name, _| key?(name) }
        @raw_values = new_raw.empty? ? nil : new_raw
      end

      # Returns the name the header is stored under, ignoring case, or the
      # normalized key if there is no such header.
      #: (Object key) -> String
      def stored_key(key)
        key = KeyMap[key]
        @names.fetch(key.downcase, key)
      end

      # Runs the block, then rebuilds the name index even if the block raised
      # or exited early, as the underlying Hash may already be partially mutated.
      #
      # @yield the mutation of the Hash
      #: () { () -> untyped } -> untyped
      def rebuilding_names(&block)
        yield
      ensure
        rebuild_names
      end

      #: -> void
      def rebuild_names
        @names = each_key.to_h { |key| [KeyMap[key].downcase, key] }
        return unless @raw_values

        @raw_values.select! { |key, _| key?(key) }
        @raw_values = nil if @raw_values.empty?
      end

      # Join multiple values with a comma.
      #: (untyped key, String? value) -> void
      def add_parsed(key, value)
        if key?(key)
          values = get_all(key) << value.to_s
          self[key] = "#{self[key]}, #{value}"
          (@raw_values ||= {})[stored_key(key)] = values.map(&:to_s)
        else
          self[key] = value
        end
      end
    end
  end
end

# This file stays at +typed: true+. Headers fixes the key and value types of Hash (+K+ and +V+), so
# users see String keys and still write +Faraday::Utils::Headers+ without type arguments.
# +typed: strict+ asks for the third type member too (+Elem+, error 5036), and Tapioca 0.20.0
# writes a broken RBI for +Elem = [String, untyped]+. Strict mode also requires a comment signature
# on every method (error 7017), and some cannot have one: +fetch+ forwards with +...+ (error 3552),
# and +delete_if+, +keep_if+, +reject!+ and +select!+ call +super+ without a block, which the
# signatures of Hash do not allow (error 7002). Those are signed in rbi/faraday.rbi.
