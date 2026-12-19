// Notices.swift — what the play has from others, and the notices their licences ask the app to show: the two faces
// (the SIL Open Font License, Fonts/OFL-*.txt) and the code ported into it, V8's sums with fdlibm's beneath them
// (NitiCore/JSMath.swift) and parts of Chromium's Web Audio (NitiSound), whose licences are native/licenses, a folder
// of the app. The texts are wrapped for a terminal; here they are set as paragraphs again, for a phone to wrap.

import Foundation

struct Notice {
  let name: String
  /// what the play has from it
  let use: String
  /// the text, a file of the app's: its name, and the folder it is in
  let file: String
  var folder: String? = nil
  /// the file begins with a note for the repository, up to its first rule, which the app leaves out
  var fromRule = false

  static let all: [Notice] = [
    Notice(name: "Bodoni Moda", use: "the type of the titles and the texts", file: "OFL-BodoniModa"),
    Notice(name: "IBM Plex Mono", use: "the type of the numbers and the labels", file: "OFL-IBMPlexMono"),
    Notice(name: "V8", use: "the sums of the stage, its sines and the rest, worked out as V8 works them out",
           file: "V8", folder: "licenses"),
    Notice(name: "fdlibm", use: "the same sums, as V8 has them from Sun’s fdlibm", file: "fdlibm",
           folder: "licenses"),
    Notice(name: "Chromium", use: "the sounds, a port of parts of Chromium’s Web Audio", file: "Chromium",
           folder: "licenses", fromRule: true),
  ]

  /// the notices set as paragraphs, read once (none for a file the app is missing)
  static let paragraphs: [[NoticePara]] = all.map { $0.text().map(NoticePara.parse) ?? [] }

  /// the notice's text as the app has it
  func text(in bundle: Bundle = .main) -> String? {
    guard let url = bundle.url(forResource: file, withExtension: "txt", subdirectory: folder),
          let s = try? String(contentsOf: url, encoding: .utf8) else { return nil }
    guard fromRule else { return s }
    let lines = s.components(separatedBy: "\n")
    guard let i = lines.firstIndex(where: NoticePara.isRule) else { return s }
    return lines[i...].joined(separator: "\n")
  }
}

/// a paragraph of a notice
enum NoticePara: Equatable {
  /// a line of dashes between parts
  case rule
  /// a line heading what follows: PREAMBLE, or "audio_utilities.cc, vector_math.cc (from WebKit)"
  case head(String)
  case text(String)
  /// an item of a list: its mark ("•", "1.", "2)") and its text
  case item(String, String)

  /// a line of its own saying whose the work is: "Copyright 2015 The Chromium Authors", "Copyright © 2017 IBM Corp."
  var isCopyright: Bool {
    if case .text(let s) = self { return NoticePara.isCopyright(s) }
    return false
  }

  /// a text wrapped as plain text is (lines of some 70 letters, a blank line between paragraphs) as paragraphs
  static func parse(_ text: String) -> [NoticePara] {
    var out: [NoticePara] = []
    var cur: (mark: String?, text: String)? = nil
    func flush() {
      if let c = cur { out.append(c.mark.map { .item($0, c.text) } ?? .text(c.text)) }
      cur = nil
    }
    for raw in text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n") {
      let line = raw.trimmingCharacters(in: .whitespaces)
      if line.isEmpty { flush(); continue }
      if isRule(line) { flush(); if let last = out.last, last != .rule { out.append(.rule) }; continue }
      if cur == nil, isHead(line) { out.append(.head(line)); continue }
      if isCopyright(line) { flush(); out.append(.text(line)); continue }
      if let (m, t) = mark(line) { flush(); cur = (m, t); continue }
      if let c = cur { cur = (c.mark, c.text + " " + line) } else { cur = (nil, line) }
    }
    flush()
    // a part's first line heads it if it ends in a colon ("Chromium (files marked …):") or is all the part there is
    // (the OFL's "SIL OPEN FONT LICENSE Version 1.1 - 26 February 2007", between two rules)
    for i in out.indices {
      guard case .text(let s) = out[i], i == 0 || out[i - 1] == .rule, !NoticePara.isCopyright(s) else { continue }
      if s.hasSuffix(":"), !s.dropLast().contains(":") {
        out[i] = .head(String(s.dropLast()))
      } else if i > 0, i + 1 < out.count, out[i + 1] == .rule {
        out[i] = .head(s)
      }
    }
    while out.last == .rule { out.removeLast() }
    return out
  }

  static func isRule(_ line: String) -> Bool {
    let l = line.trimmingCharacters(in: .whitespaces)
    return l.count >= 8 && l.allSatisfy { $0 == "-" }
  }

  /// a short line in capitals: PREAMBLE, PERMISSION & CONDITIONS
  static func isHead(_ line: String) -> Bool {
    line.count <= 40 && line.contains(where: \.isLetter) && line.allSatisfy { $0.isUppercase || $0 == " " || $0 == "&" }
  }

  /// "Copyright" and a year, "(C)" or "©" (and not the OFL's "Copyright Holder(s)", which a line can begin with)
  static func isCopyright(_ line: String) -> Bool {
    guard line.hasPrefix("Copyright ") else { return false }
    guard let c = line.dropFirst("Copyright ".count).first else { return false }
    return c.isNumber || c == "(" || c == "©"
  }

  /// the mark of an item: "* ", "• ", "- ", or a number of one or two digits and "." or ")", then a space or more
  static func mark(_ line: String) -> (String, String)? {
    if let f = line.first, "*•-".contains(f), line.dropFirst().first == " " {
      return ("•", line.dropFirst(2).trimmingCharacters(in: .whitespaces))
    }
    let digits = line.prefix(while: { $0.isASCII && $0.isNumber })
    let rest = line.dropFirst(digits.count)
    guard (1...2).contains(digits.count), let p = rest.first, p == "." || p == ")", rest.dropFirst().first == " " else {
      return nil
    }
    return (String(digits) + String(p), rest.dropFirst(2).trimmingCharacters(in: .whitespaces))
  }
}
