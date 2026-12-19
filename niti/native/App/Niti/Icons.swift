// Icons.swift — the page's icons (their SVG paths in template.html, on a 24 × 24 box): the spark, the programme (a bar
// with three threads), the restart (a turning arrow), close and back.

import SwiftUI

/// a path drawn on a 24 × 24 box, scaled to the rect
private func box(_ rect: CGRect, _ draw: (inout Path, (CGFloat, CGFloat) -> CGPoint) -> Void) -> Path {
  let k = min(rect.width, rect.height) / 24
  let x0 = rect.midX - 12 * k, y0 = rect.midY - 12 * k
  var p = Path()
  draw(&p) { CGPoint(x: x0 + $0 * k, y: y0 + $1 * k) }
  return p
}

/// a spark: four points curving in (the star of the stars)
struct SparkShape: Shape {
  func path(in rect: CGRect) -> Path {
    box(rect) { p, q in
      p.move(to: q(12, 1.5))
      p.addCurve(to: q(22.5, 12), control1: q(12.6, 7), control2: q(17, 11.4))
      p.addCurve(to: q(12, 22.5), control1: q(17, 12.6), control2: q(12.6, 17))
      p.addCurve(to: q(1.5, 12), control1: q(11.4, 17), control2: q(7, 12.6))
      p.addCurve(to: q(12, 1.5), control1: q(7, 11.4), control2: q(11.4, 7))
      p.closeSubpath()
    }
  }
}

/// the programme: a control bar and its threads (stroked), with their ends (filled: MenuDots)
struct MenuBar: Shape {
  func path(in rect: CGRect) -> Path {
    box(rect) { p, q in p.move(to: q(4, 6)); p.addLine(to: q(20, 6)) }
  }
}
struct MenuThreads: Shape {
  func path(in rect: CGRect) -> Path {
    box(rect) { p, q in
      p.move(to: q(8, 6)); p.addLine(to: q(8, 15))
      p.move(to: q(12, 6)); p.addLine(to: q(12, 18))
      p.move(to: q(16, 6)); p.addLine(to: q(16, 13))
    }
  }
}
struct MenuDots: Shape {
  func path(in rect: CGRect) -> Path {
    let k = min(rect.width, rect.height) / 24
    return box(rect) { p, q in
      for c in [(8.0, 16.5), (12.0, 19.5), (16.0, 14.5)] {
        let o = q(CGFloat(c.0), CGFloat(c.1)), r = 1.4 * k
        p.addEllipse(in: CGRect(x: o.x - r, y: o.y - r, width: 2 * r, height: 2 * r))
      }
    }
  }
}

/// restart: an arc of seven round the middle, from the right three quarters and more of the way round, and its head
struct RestartShape: Shape {
  func path(in rect: CGRect) -> Path {
    box(rect) { p, q in
      let n = 63
      for i in 0...n {
        let a = Double(i) / Double(n) * (7 * Double.pi / 4)
        let pt = q(CGFloat(12 + 7 * cos(a)), CGFloat(12 + 7 * sin(a)))
        if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
      }
      p.move(to: q(19, 4.5)); p.addLine(to: q(19, 8)); p.addLine(to: q(15.5, 8))
    }
  }
}

struct CloseShape: Shape {
  func path(in rect: CGRect) -> Path {
    box(rect) { p, q in
      p.move(to: q(6, 6)); p.addLine(to: q(18, 18))
      p.move(to: q(18, 6)); p.addLine(to: q(6, 18))
    }
  }
}

struct BackShape: Shape {
  func path(in rect: CGRect) -> Path {
    box(rect) { p, q in p.move(to: q(15, 5)); p.addLine(to: q(8, 12)); p.addLine(to: q(15, 19)) }
  }
}

/// the icons as the page draws them: 22 points, stroked 1.6 (the threads 1.1) with round ends
struct MenuIcon: View {
  var body: some View {
    ZStack {
      MenuBar().stroke(style: StrokeStyle(lineWidth: 1.6 * 22 / 24, lineCap: .round))
      MenuThreads().stroke(style: StrokeStyle(lineWidth: 1.1 * 22 / 24, lineCap: .round))
      MenuDots().fill()
    }
    .frame(width: 22, height: 22)
  }
}
struct RestartIcon: View {
  var body: some View {
    RestartShape().stroke(style: StrokeStyle(lineWidth: 1.6 * 22 / 24, lineCap: .round, lineJoin: .round))
      .frame(width: 22, height: 22)
  }
}
struct CloseIcon: View {
  var body: some View {
    CloseShape().stroke(style: StrokeStyle(lineWidth: 1.6 * 22 / 24, lineCap: .round)).frame(width: 22, height: 22)
  }
}
struct BackIcon: View {
  var body: some View {
    BackShape().stroke(style: StrokeStyle(lineWidth: 1.6 * 22 / 24, lineCap: .round, lineJoin: .round)).frame(width: 22, height: 22)
  }
}

/// a row of sparks: the taken ones white and a little larger, the rest dark
struct Sparks: View {
  let got: Int, of: Int
  var size: CGFloat = 11
  var gap: CGFloat = 7
  var body: some View {
    HStack(spacing: gap) {
      ForEach(0..<max(0, of), id: \.self) { i in
        SparkShape()
          .fill(i < got ? Ink.ink : Ink.starOff)
          .frame(width: size, height: size)
          .scaleEffect(i < got ? 1.15 : 1)
          .animation(.easeOut(duration: 0.3), value: got)
      }
    }
  }
}
