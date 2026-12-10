class Faraday::Logging::Formatter
  sig { params(args: T.untyped, kwargs: T.untyped, block: T.untyped).returns(T.untyped) }
  def debug(*args, **kwargs, &block); end

  sig { params(args: T.untyped, kwargs: T.untyped, block: T.untyped).returns(T.untyped) }
  def info(*args, **kwargs, &block); end

  sig { params(args: T.untyped, kwargs: T.untyped, block: T.untyped).returns(T.untyped) }
  def warn(*args, **kwargs, &block); end

  sig { params(args: T.untyped, kwargs: T.untyped, block: T.untyped).returns(T.untyped) }
  def error(*args, **kwargs, &block); end

  sig { params(args: T.untyped, kwargs: T.untyped, block: T.untyped).returns(T.untyped) }
  def fatal(*args, **kwargs, &block); end
end

class Faraday::RackBuilder
  sig do
    params(
      klass: T.any(T::Module[T.untyped], ::Symbol),
      args: T.untyped,
      kwargs: T.untyped,
      block: T.nilable(T.proc.params(arg0: T.untyped).returns(T.untyped))
    ).returns(T.untyped)
  end
  def use(klass, *args, **kwargs, &block); end

  sig do
    params(
      key: ::Symbol,
      args: T.untyped,
      kwargs: T.untyped,
      block: T.nilable(T.proc.params(arg0: T.untyped).returns(T.untyped))
    ).returns(T.untyped)
  end
  def request(key, *args, **kwargs, &block); end

  sig do
    params(
      args: T.untyped,
      kwargs: T.untyped,
      block: T.nilable(T.proc.params(arg0: T.untyped).returns(T.untyped))
    ).returns(T.untyped)
  end
  def response(*args, **kwargs, &block); end

  sig do
    params(
      index: T.any(::Integer, ::Faraday::RackBuilder::Handler, T::Module[T.untyped], ::String, ::Symbol),
      args: T.untyped,
      kwargs: T.untyped,
      block: T.nilable(T.proc.params(arg0: T.untyped).returns(T.untyped))
    ).returns(T.untyped)
  end
  def insert(index, *args, **kwargs, &block); end

  sig do
    params(
      index: T.any(::Integer, ::Faraday::RackBuilder::Handler, T::Module[T.untyped], ::String, ::Symbol),
      args: T.untyped,
      kwargs: T.untyped,
      block: T.nilable(T.proc.params(arg0: T.untyped).returns(T.untyped))
    ).returns(T.untyped)
  end
  def insert_before(index, *args, **kwargs, &block); end

  sig do
    params(
      index: T.any(::Integer, ::Faraday::RackBuilder::Handler, T::Module[T.untyped], ::String, ::Symbol),
      args: T.untyped,
      kwargs: T.untyped,
      block: T.nilable(T.proc.params(arg0: T.untyped).returns(T.untyped))
    ).returns(T.untyped)
  end
  def insert_after(index, *args, **kwargs, &block); end

  sig do
    params(
      index: T.any(::Integer, ::Faraday::RackBuilder::Handler, T::Module[T.untyped], ::String, ::Symbol),
      args: T.untyped,
      kwargs: T.untyped,
      block: T.nilable(T.proc.params(arg0: T.untyped).returns(T.untyped))
    ).returns(T.untyped)
  end
  def swap(index, *args, **kwargs, &block); end
end

class Faraday::Utils::Headers
  sig do
    params(
      key: ::Object,
      args: T.untyped,
      kwargs: T.untyped,
      block: T.nilable(T.proc.params(key: ::String).returns(T.untyped))
    ).returns(T.untyped)
  end
  def fetch(key, *args, **kwargs, &block); end

  sig { params(block: T.proc.params(key: ::String, value: T.untyped).returns(T.untyped)).returns(T.self_type) }
  sig { returns(T::Enumerator[[::String, T.untyped]]) }
  def delete_if(&block); end

  sig { params(block: T.proc.params(key: ::String, value: T.untyped).returns(T.untyped)).returns(T.self_type) }
  sig { returns(T::Enumerator[[::String, T.untyped]]) }
  def keep_if(&block); end

  sig do
    params(block: T.proc.params(key: ::String, value: T.untyped).returns(T.untyped)).returns(T.nilable(T.self_type))
  end
  sig { returns(T::Enumerator[[::String, T.untyped]]) }
  def reject!(&block); end

  sig do
    params(block: T.proc.params(key: ::String, value: T.untyped).returns(T.untyped)).returns(T.nilable(T.self_type))
  end
  sig { returns(T::Enumerator[[::String, T.untyped]]) }
  def select!(&block); end

  sig do
    params(block: T.proc.params(key: ::String, value: T.untyped).returns(T.untyped)).returns(T.nilable(T.self_type))
  end
  sig { returns(T::Enumerator[[::String, T.untyped]]) }
  def filter!(&block); end
end

class Faraday::Utils::ParamsHash
  sig do
    params(
      key: ::Object,
      args: T.untyped,
      kwargs: T.untyped,
      block: T.nilable(T.proc.params(key: ::String).returns(T.untyped))
    ).returns(T.untyped)
  end
  def fetch(key, *args, **kwargs, &block); end
end
