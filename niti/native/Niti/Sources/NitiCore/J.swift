// J.swift — the level data as JavaScript sees it.
//
// The levels were written for core.js and are read with its rules: a missing field is null, `x || d` takes d for
// 0, false, NaN and null, `x != null ? x : d` only for null. A small parser of its own keeps the numbers exactly
// as JSON.stringify wrote them (shortest round trip, read back correctly rounded) on every platform.

public enum J: Equatable {
  case null
  case bool(Bool)
  case num(Double)
  case str(String)
  case arr([J])
  case obj([String: J])

  public subscript(_ k: String) -> J {
    if case .obj(let o) = self { return o[k] ?? .null }
    return .null
  }
  public subscript(_ i: Int) -> J {
    if case .arr(let a) = self, i >= 0, i < a.count { return a[i] }
    return .null
  }

  /// the number, or nil for null and anything that is not a number
  public var num: Double? { if case .num(let d) = self { return d }; return nil }
  public var str: String? { if case .str(let s) = self { return s }; return nil }
  public var arr: [J]? { if case .arr(let a) = self { return a }; return nil }
  public var items: [J] { arr ?? [] }
  public var isArray: Bool { if case .arr = self { return true }; return false }
  public var isNum: Bool { if case .num = self { return true }; return false }
  public var isStr: Bool { if case .str = self { return true }; return false }
  /// JS `x != null`
  public var exists: Bool { if case .null = self { return false }; return true }
  /// JS truthiness
  public var truthy: Bool {
    switch self {
    case .null: return false
    case .bool(let b): return b
    case .num(let d): return d != 0 && !d.isNaN
    case .str(let s): return !s.isEmpty
    case .arr, .obj: return true
    }
  }
  /// JS `x || d` where x is meant as a number (true counts as 1)
  public func or(_ d: Double) -> Double {
    switch self {
    case .num(let v): return v != 0 && !v.isNaN ? v : d
    case .bool(let b): return b ? 1 : d
    default: return d
    }
  }
  /// JS `x != null ? x : d` for a number
  public func nn(_ d: Double) -> Double { num ?? d }
  /// JS `x || d` for a string
  public func or(_ d: String) -> String {
    if case .str(let s) = self, !s.isEmpty { return s }
    return d
  }
  /// the number as an index: only a whole number is one (JS finds nothing at a[1.5] or a[NaN])
  public var int: Int? { num.flatMap { $0.isFinite && $0 == $0.rounded(.towardZero) && Swift.abs($0) < 1e15 ? Int($0) : nil } }
  /// JS `+x` for a number or a numeric string
  public var asNumber: Double? {
    switch self {
    case .num(let d): return d
    case .str(let s): return Double(s)
    default: return nil
    }
  }
  public var numbers: [Double] { items.map { $0.num ?? .nan } }

  // MARK: parsing

  public enum ParseError: Error { case bad(Int) }

  public static func parse(_ text: String) throws -> J {
    var p = Parser(bytes: Array(text.utf8))
    p.ws()
    let v = try p.value()
    p.ws()
    if p.i != p.bytes.count { throw ParseError.bad(p.i) }
    return v
  }

  private struct Parser {
    let bytes: [UInt8]
    var i = 0
    init(bytes: [UInt8]) { self.bytes = bytes }

    mutating func ws() {
      while i < bytes.count, bytes[i] == 0x20 || bytes[i] == 0x0A || bytes[i] == 0x0D || bytes[i] == 0x09 { i += 1 }
    }
    mutating func lit(_ s: String, _ v: J) throws -> J {
      let u = Array(s.utf8)
      guard i + u.count <= bytes.count, Array(bytes[i..<i + u.count]) == u else { throw ParseError.bad(i) }
      i += u.count
      return v
    }
    mutating func value() throws -> J {
      guard i < bytes.count else { throw ParseError.bad(i) }
      switch bytes[i] {
      case UInt8(ascii: "{"):
        i += 1
        var o: [String: J] = [:]
        ws()
        if i < bytes.count, bytes[i] == UInt8(ascii: "}") { i += 1; return .obj(o) }
        while true {
          ws()
          guard case .str(let k) = try string() else { throw ParseError.bad(i) }
          ws()
          guard i < bytes.count, bytes[i] == UInt8(ascii: ":") else { throw ParseError.bad(i) }
          i += 1
          ws()
          o[k] = try value()
          ws()
          guard i < bytes.count else { throw ParseError.bad(i) }
          if bytes[i] == UInt8(ascii: ",") { i += 1; continue }
          if bytes[i] == UInt8(ascii: "}") { i += 1; return .obj(o) }
          throw ParseError.bad(i)
        }
      case UInt8(ascii: "["):
        i += 1
        var a: [J] = []
        ws()
        if i < bytes.count, bytes[i] == UInt8(ascii: "]") { i += 1; return .arr(a) }
        while true {
          ws()
          a.append(try value())
          ws()
          guard i < bytes.count else { throw ParseError.bad(i) }
          if bytes[i] == UInt8(ascii: ",") { i += 1; continue }
          if bytes[i] == UInt8(ascii: "]") { i += 1; return .arr(a) }
          throw ParseError.bad(i)
        }
      case UInt8(ascii: "\""): return try string()
      case UInt8(ascii: "t"): return try lit("true", .bool(true))
      case UInt8(ascii: "f"): return try lit("false", .bool(false))
      case UInt8(ascii: "n"): return try lit("null", .null)
      default: return try number()
      }
    }
    mutating func string() throws -> J {
      guard i < bytes.count, bytes[i] == UInt8(ascii: "\"") else { throw ParseError.bad(i) }
      i += 1
      var out: [UInt8] = []
      while i < bytes.count {
        let c = bytes[i]
        if c == UInt8(ascii: "\"") { i += 1; return .str(String(decoding: out, as: UTF8.self)) }
        if c == UInt8(ascii: "\\") {
          i += 1
          guard i < bytes.count else { break }
          let e = bytes[i]
          i += 1
          switch e {
          case UInt8(ascii: "n"): out.append(0x0A)
          case UInt8(ascii: "t"): out.append(0x09)
          case UInt8(ascii: "r"): out.append(0x0D)
          case UInt8(ascii: "b"): out.append(0x08)
          case UInt8(ascii: "f"): out.append(0x0C)
          case UInt8(ascii: "u"):
            guard i + 4 <= bytes.count, var code = UInt32(String(decoding: bytes[i..<i + 4], as: UTF8.self), radix: 16) else { throw ParseError.bad(i) }
            i += 4
            // a surrogate pair
            if code >= 0xD800, code < 0xDC00, i + 6 <= bytes.count, bytes[i] == UInt8(ascii: "\\"), bytes[i + 1] == UInt8(ascii: "u"),
              let lo = UInt32(String(decoding: bytes[i + 2..<i + 6], as: UTF8.self), radix: 16), lo >= 0xDC00, lo < 0xE000 {
              code = 0x10000 + ((code - 0xD800) << 10) + (lo - 0xDC00)
              i += 6
            }
            out.append(contentsOf: Array(String(Character(Unicode.Scalar(code) ?? "?")).utf8))
          default: out.append(e)
          }
          continue
        }
        out.append(c)
        i += 1
      }
      throw ParseError.bad(i)
    }
    mutating func number() throws -> J {
      let s = i
      while i < bytes.count {
        let c = bytes[i]
        if (c >= 0x30 && c <= 0x39) || c == UInt8(ascii: "-") || c == UInt8(ascii: "+") || c == UInt8(ascii: ".") || c == UInt8(ascii: "e") || c == UInt8(ascii: "E") { i += 1 } else { break }
      }
      guard i > s, let d = Double(String(decoding: bytes[s..<i], as: UTF8.self)) else { throw ParseError.bad(s) }
      return .num(d)
    }
  }
}

/// `+s` of JS for an index written in text ('s3' gives 3); text that is no whole number gives -1, which finds nothing
/// (in JS: NaN or a fraction, which find nothing either)
func jsIndex<S: StringProtocol>(_ s: S) -> Int {
  if s.isEmpty { return 0 }
  guard let d = Double(String(s)), d.isFinite, d == d.rounded(.towardZero), Swift.abs(d) < 1e15 else { return -1 }
  return Int(d)
}
