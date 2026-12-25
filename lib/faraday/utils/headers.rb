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

      # Builds headers like Hash.[], normalizing the names like Headers.new.
      #: (*untyped args) -> instance
      def self.[](*args)
        new.update(super)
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
        update(hash) if hash
      end

      #: -> void
      def initialize_names
        @names = {}
      end

      # on dup/clone, we need to duplicate @names hash
      #: (Headers other) -> void
      def initialize_copy(other)
        super
        @names = other.names.dup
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
        key = KeyMap[key] unless key.is_a?(String)
        super || super(@names[key] || @names[key.downcase])
      end

      #: (Object key, untyped val) -> untyped
      def []=(key, val)
        key = KeyMap[key] unless key.is_a?(String)
        key = @names[key] || (@names[key.downcase] ||= key)
        # join multiple values with a comma
        val = val.to_ary.join(', ') if !val.is_a?(String) && val.respond_to?(:to_ary)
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

      # Like Hash#delete, calls the optional block with the header name when the header is not set.
      # That case does not go through +super+, which would raise on frozen headers. The block is not
      # named in the call to +super+, because Sorbet rejects an explicit +&block+ there (error 7002).
      #: (Object key) ?{ (String key) -> untyped } -> untyped
      def delete(key, &_block)
        key = KeyMap[key] unless key.is_a?(String)
        downcased = key.downcase
        name = @names[downcased]
        return block_given? ? yield(key) : nil unless name

        @names.delete(downcased)
        super(name)
      end

      #: -> self
      def clear
        @names.clear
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
        args.empty? && !block ? super : rebuilding_names { super }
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
        key = KeyMap[key] unless key.is_a?(String)
        @names.include?(key) || @names.include?(key.downcase)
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

      #: (untyped other) -> self
      def merge!(other)
        other.each { |k, v| self[k] = v }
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
        return unless header_string

        pos = 0
        last_http = header_string.rindex("\r\nHTTP/")
        if last_http || header_string.start_with?('HTTP/')
          eol = header_string.index("\r\n", last_http.to_i + 2)
          return unless eol

          pos = eol + 2
        end

        ascii = header_string.ascii_only?
        len = header_string.length
        while pos < len
          line_start = pos
          line_end = header_string.index("\r\n", pos) || len
          pos = line_end + 2
          next if line_end == line_start

          colon = header_string.index(':', line_start)
          if colon && colon < line_end
            val_start = colon + 1
            val_start += 1 if ascii && header_string.getbyte(val_start) == 32
            val = header_string[val_start, line_end - val_start] #: as String
            val.sub!(/\A\s+/, '') if val.start_with?(' ', "\t", "\r", "\n", "\f", "\v")
            add_parsed(header_string[line_start, colon - line_start], val)
          else
            add_parsed(header_string[line_start, line_end - line_start], nil)
          end
        end
      end

      protected

      #: Hash[String, untyped]
      attr_reader :names

      private

      # Returns the name the header is stored under, ignoring case, or the
      # normalized key if there is no such header.
      #: (Object key) -> String
      def stored_key(key)
        key = KeyMap[key] unless key.is_a?(String)
        @names[key] || @names.fetch(key.downcase, key)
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
      end

      # Join multiple values with a comma, skipping empty ones. The value is nil when the header
      # line has no colon.
      #: (untyped key, String? value) -> void
      def add_parsed(key, value)
        stored = self[key]
        self[key] = if value.to_s.empty?
                      stored || value
                    elsif stored.to_s.empty?
                      value
                    else
                      "#{stored}, #{value}"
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
