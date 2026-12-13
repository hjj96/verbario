// Levels.swift — the 120 levels, as native/tools/export-levels.js writes them from src/levels.js.

import Foundation

public enum Levels {
  /// all levels in programme order
  public static let all: [J] = {
    guard let url = Bundle.module.url(forResource: "levels", withExtension: "json"),
          let data = try? Data(contentsOf: url), let text = String(data: data, encoding: .utf8),
          let v = try? J.parse(text), let a = v.arr else { return [] }
    return a
  }()
  public static func load(_ path: String) throws -> [J] {
    let text = try String(contentsOfFile: path, encoding: .utf8)
    return try J.parse(text).arr ?? []
  }
}
