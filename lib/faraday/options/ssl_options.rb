# typed: strict
# frozen_string_literal: true

module Faraday
  # SSL-related options.
  #
  # Besides the accessors, it keeps the Struct-style reads it had when it was an
  # {Options} (+[]+, +fetch+, +key?+), which adapters rely on, e.g.
  # +env[:ssl].fetch(:verify, true)+, see {StructCompat}.
  class SSLOptions < BaseOptions
    include StructCompat

    MEMBERS = %i[verify verify_hostname hostname
                 ca_file ca_path verify_mode
                 cert_store client_cert client_key
                 certificate private_key verify_depth
                 version min_version max_version ciphers].freeze

    # @return [Boolean, nil] whether to verify SSL certificates or not
    #: bool?
    attr_accessor :verify

    # @return [Boolean, nil] whether to enable hostname verification on server certificates
    #   during the handshake or not (see https://github.com/ruby/openssl/pull/60)
    #: bool?
    attr_accessor :verify_hostname

    # @return [String, nil] Server hostname used for SNI (see https://ruby-doc.org/stdlib-2.5.1/libdoc/openssl/rdoc/OpenSSL/SSL/SSLSocket.html#method-i-hostname-3D)
    #: String?
    attr_accessor :hostname

    # @return [String, nil] CA file
    #: String?
    attr_accessor :ca_file

    # @return [String, nil] CA path
    #: String?
    attr_accessor :ca_path

    # @return [Integer, nil] Any +OpenSSL::SSL::+ constant (see https://ruby-doc.org/stdlib-2.5.1/libdoc/openssl/rdoc/OpenSSL/SSL.html)
    #: Integer?
    attr_accessor :verify_mode

    # @return [OpenSSL::X509::Store, nil] certificate store. It is not built lazily,
    #   adapters create their own default one when it is not set.
    #: OpenSSL::X509::Store?
    attr_accessor :cert_store

    # @return [String, OpenSSL::X509::Certificate, Array<String, OpenSSL::X509::Certificate>, nil]
    #   client certificate, or an Array of certificates (the first one is the
    #   client certificate, the rest are its chain, see the +net_http+ adapter)
    #: (String | OpenSSL::X509::Certificate | Array[String | OpenSSL::X509::Certificate])?
    attr_accessor :client_cert

    # @return [String, OpenSSL::PKey::PKey, nil] client key (an +OpenSSL::PKey::RSA+, +DSA+ or +EC+ key)
    #: (String | OpenSSL::PKey::PKey)?
    attr_accessor :client_key

    # @return [String, OpenSSL::X509::Certificate, nil] certificate (Excon only)
    #: (String | OpenSSL::X509::Certificate)?
    attr_accessor :certificate

    # @return [String, OpenSSL::PKey::PKey, nil] private key (Excon only)
    #: (String | OpenSSL::PKey::PKey)?
    attr_accessor :private_key

    # @return [Integer, nil] maximum depth for the certificate chain verification
    #: Integer?
    attr_accessor :verify_depth

    # @return [Integer, String, Symbol, nil] SSL version (see https://ruby-doc.org/stdlib-2.5.1/libdoc/openssl/rdoc/OpenSSL/SSL/SSLContext.html#method-i-ssl_version-3D)
    #: (Integer | String | Symbol)?
    attr_accessor :version

    # @return [Integer, String, Symbol, nil] minimum SSL version (see https://ruby-doc.org/stdlib-2.5.1/libdoc/openssl/rdoc/OpenSSL/SSL/SSLContext.html#method-i-min_version-3D)
    #: (Integer | String | Symbol)?
    attr_accessor :min_version

    # @return [Integer, String, Symbol, nil] maximum SSL version (see https://ruby-doc.org/stdlib-2.5.1/libdoc/openssl/rdoc/OpenSSL/SSL/SSLContext.html#method-i-max_version-3D)
    #: (Integer | String | Symbol)?
    attr_accessor :max_version

    # @return [String, Array<String>, nil] cipher list in OpenSSL format (see https://ruby-doc.org/stdlib-2.5.1/libdoc/openssl/rdoc/OpenSSL/SSL/SSLContext.html#method-i-ciphers-3D)
    #: (String | Array[String])?
    attr_accessor :ciphers

    # @return [Boolean] true if should verify
    #: -> bool
    def verify?
      verify != false
    end

    # @return [Boolean] true if should not verify
    #: -> bool
    def disable?
      !verify?
    end

    # @return [Boolean] true if should verify_hostname
    #: -> bool
    def verify_hostname?
      verify_hostname != false
    end
  end
end
