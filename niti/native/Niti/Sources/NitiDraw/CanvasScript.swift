// CanvasScript.swift — canvas operations written as data, [name, args...] each ("@k" names a gradient or a canvas made
// earlier in the list): a test card that native/tools/cardshot.js draws with a browser's canvas and this with ours.

import NitiCore

public enum CanvasScript {
  /// the same little language as tools/cardshot.js: [name, args...] per operation; "@k" names a gradient or canvas
  public static func run(_ ctx: Canvas, _ ops: [J], _ objs: inout [String: Any]) {
    func n(_ op: J, _ i: Int) -> Double { op[i].num ?? .nan }
    func paint(_ v: J) -> Paint {
      if let s = v.str, s.hasPrefix("@"), let g = objs[String(s.dropFirst())] as? Gradient { return .gradient(g) }
      return Paint(v.str ?? "")
    }
    for op in ops {
      let k = op[0].str ?? ""
      switch k {
      case "fillStyle": ctx.fillStyle = paint(op[1])
      case "strokeStyle": ctx.strokeStyle = paint(op[1])
      case "lineWidth": ctx.lineWidth = n(op, 1)
      case "lineCap": ctx.lineCap = LineCap(rawValue: op[1].str ?? "") ?? ctx.lineCap
      case "lineJoin": ctx.lineJoin = LineJoin(rawValue: op[1].str ?? "") ?? ctx.lineJoin
      case "miterLimit": ctx.miterLimit = n(op, 1)
      case "globalAlpha": ctx.globalAlpha = n(op, 1)
      case "globalCompositeOperation": ctx.setComposite(op[1].str ?? "")
      case "lineDashOffset": ctx.lineDashOffset = n(op, 1)
      case "setLineDash": ctx.setLineDash(op[1].items.map { $0.num ?? .nan })
      case "save": ctx.save()
      case "restore": ctx.restore()
      case "setTransform": ctx.setTransform(n(op, 1), n(op, 2), n(op, 3), n(op, 4), n(op, 5), n(op, 6))
      case "transform": ctx.transform(n(op, 1), n(op, 2), n(op, 3), n(op, 4), n(op, 5), n(op, 6))
      case "translate": ctx.translate(n(op, 1), n(op, 2))
      case "rotate": ctx.rotate(n(op, 1))
      case "scale": ctx.scale(n(op, 1), n(op, 2))
      case "beginPath": ctx.beginPath()
      case "closePath": ctx.closePath()
      case "moveTo": ctx.moveTo(n(op, 1), n(op, 2))
      case "lineTo": ctx.lineTo(n(op, 1), n(op, 2))
      case "quadraticCurveTo": ctx.quadraticCurveTo(n(op, 1), n(op, 2), n(op, 3), n(op, 4))
      case "bezierCurveTo": ctx.bezierCurveTo(n(op, 1), n(op, 2), n(op, 3), n(op, 4), n(op, 5), n(op, 6))
      case "arc": ctx.arc(n(op, 1), n(op, 2), n(op, 3), n(op, 4), n(op, 5), op[6].truthy)
      case "arcTo": ctx.arcTo(n(op, 1), n(op, 2), n(op, 3), n(op, 4), n(op, 5))
      case "ellipse": ctx.ellipse(n(op, 1), n(op, 2), n(op, 3), n(op, 4), n(op, 5), n(op, 6), n(op, 7), op[8].truthy)
      case "rect": ctx.rect(n(op, 1), n(op, 2), n(op, 3), n(op, 4))
      case "fill": ctx.fill(op[1].str == "evenodd" ? .evenodd : .nonzero)
      case "stroke": ctx.stroke()
      case "clip": ctx.clip(op[1].str == "evenodd" ? .evenodd : .nonzero)
      case "fillRect": ctx.fillRect(n(op, 1), n(op, 2), n(op, 3), n(op, 4))
      case "strokeRect": ctx.strokeRect(n(op, 1), n(op, 2), n(op, 3), n(op, 4))
      case "clearRect": ctx.clearRect(n(op, 1), n(op, 2), n(op, 3), n(op, 4))
      case "linearGradient":
        let g = Gradient(.linear(n(op, 2), n(op, 3), n(op, 4), n(op, 5)))
        for s in op[6].items { g.addColorStop(s[0].num ?? .nan, Paint(s[1].str ?? "")) }
        objs[op[1].str ?? ""] = g
      case "radialGradient":
        let g = Gradient(.radial(n(op, 2), n(op, 3), n(op, 4), n(op, 5), n(op, 6), n(op, 7)))
        for s in op[8].items { g.addColorStop(s[0].num ?? .nan, Paint(s[1].str ?? "")) }
        objs[op[1].str ?? ""] = g
      case "offscreen":
        let o = ctx.makeCanvas(Int(n(op, 2)), Int(n(op, 3)))
        run(o, op[4].items, &objs)
        objs[op[1].str ?? ""] = o
      case "drawImage":
        guard let img = objs[op[1].str ?? ""] as? Canvas else { break }
        let a = op.items.dropFirst(2).map { $0.num ?? .nan }
        if a.count == 2 { ctx.drawImage(img, a[0], a[1]) }
        else if a.count == 4 { ctx.drawImage(img, a[0], a[1], a[2], a[3]) }
        else if a.count == 8 { ctx.drawImage(img, a[0], a[1], a[2], a[3], a[4], a[5], a[6], a[7]) }
      default: break
      }
    }
  }

  public static func run(_ ctx: Canvas, _ ops: [J]) {
    var objs: [String: Any] = [:]
    run(ctx, ops, &objs)
  }
}
