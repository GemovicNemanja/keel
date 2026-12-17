/// One node of a document: its value and the half-open byte offsets of the bytes that wrote it,
/// counted in the whole input even when only a slice of it was read (`spec/yaml/README.md`, Spans).
///
/// Equality compares strings and keys as Swift does, by canonical equivalence; the reader itself
/// never normalizes, so two keys that differ only in normalization are two entries of a mapping.
public struct YAMLNode: Sendable, Equatable {
  /// The node's value.
  public let value: YAMLValue
  /// The node's span: an empty node spans zero bytes where it would stand.
  public let span: Range<Int>
}

/// The values the subset resolves. Each has a JSON form: an integer is a JSON integer within
/// ±9,007,199,254,740,991, a number a finite double, a mapping an object with unique string keys.
public enum YAMLValue: Sendable, Equatable {
  /// `null` or an empty node, as the profile allows.
  case null
  /// `true` or `false`.
  case bool(Bool)
  /// A plain integer.
  case integer(Int)
  /// A plain number with a fraction or, when the profile allows, an exponent.
  case number(Double)
  /// Any string: plain, quoted or a block scalar, with the exact Unicode scalars the bytes encode.
  case string(String)
  /// A block or flow sequence.
  case sequence([YAMLNode])
  /// A block or flow mapping, its entries in document order.
  case mapping([YAMLEntry])
}

/// One entry of a mapping.
public struct YAMLEntry: Sendable, Equatable {
  /// The key, always a string.
  public let key: String
  /// The key's span, quotes included; an empty key is refused, so it never spans zero bytes.
  public let keySpan: Range<Int>
  /// The entry's value.
  public let value: YAMLNode
}

/// Why bytes are no document of the subset: the first problem met reading forward, as a kind and
/// the bytes it spans (`spec/yaml/README.md`, Error kinds and Which problem is reported).
public struct YAMLError: Error, Sendable, Equatable {
  /// What is wrong. A consumer maps each kind to its own diagnostic code.
  public let kind: YAMLErrorKind
  /// The bytes the problem spans, offsets into the whole input.
  public let span: Range<Int>
}

/// The closed set of error kinds. Each raw value is the kind's name in the corpus.
public enum YAMLErrorKind: String, Sendable, CaseIterable {
  /// A plain scalar or key with more than one reading, an empty key, or a refused flow colon.
  case ambiguousScalar = "ambiguous_scalar"
  /// A collection nested deeper than the reader's limit.
  case depthExceeded = "depth_exceeded"
  /// A key equal to an earlier key of its mapping.
  case duplicateKey = "duplicate_key"
  /// Bytes that are not UTF-8, a NUL, a bare CR, or a byte-order mark the profile refuses.
  case encoding
  /// A YAML feature the subset leaves out: directives, markers, anchors, aliases, tags and more.
  case forbiddenFeature = "forbidden_feature"
  /// A construct across lines, or a folded scalar, that the profile refuses.
  case multiline
  /// Under split error kinds, a plain scalar that starts like a number and is no number.
  case mustQuote = "must_quote"
  /// A null the profile refuses.
  case null
  /// Under split error kinds, a plain scalar that is a number in a form the subset leaves out.
  case numberForm = "number_form"
  /// An integer beyond ±9,007,199,254,740,991, or a number that is not finite as a double.
  case numberOutOfRange = "number_out_of_range"
  /// Text that is not YAML 1.2.2 or not in the subset's grammar; it spans the whole document.
  case syntax
  /// Under split error kinds, a tab in indentation.
  case tabIndent = "tab_indent"
}
