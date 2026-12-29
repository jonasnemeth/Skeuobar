// Copyright (C) 2026 Jonas Nemeth
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import SwiftUI

extension RGB {
    func cgColor(alpha: Double) -> CGColor {
        CGColor(srgbRed: r, green: g, blue: b, alpha: alpha)
    }

    /// For use with ColorPicker.
    var color: Color {
        get { Color(.sRGB, red: r, green: g, blue: b, opacity: 1) }
        set {
            guard let c = NSColor(newValue).usingColorSpace(.sRGB) else { return }
            self = RGB(r: Double(c.redComponent),
                       g: Double(c.greenComponent),
                       b: Double(c.blueComponent)).clamped
        }
    }
}

/// Draws a theme. The overlay, previews and list icons all share this code.
enum BarRenderer {
    /// One connected area of the bar.
    struct Piece {
        var path: CGPath
        /// Path that the border and the highlight follow.
        var edge: CGPath
        /// The bar itself, without the corners below it.
        var body: CGRect
        /// Radius of floating shapes, otherwise 0.
        var radius: CGFloat
    }

    /// Fixed seed, so textures do not flicker between redraws.
    private struct Noise {
        var state: UInt64
        mutating func next() -> CGFloat {
            state = (state &* 1_103_515_245 &+ 12_345) & 0x7FFF_FFFF
            return CGFloat(state) / CGFloat(0x7FFF_FFFF)
        }
    }

    // MARK: Shapes

    /// - Parameters:
    ///   - bar: the menu bar area, origin at the bottom left
    ///   - islands: the areas left and right of the notch, if there is one
    static func pieces(_ t: Theme, bar: CGRect, islands: [CGRect]) -> [Piece] {
        let radius = CGFloat(t.cornerRadius)

        switch t.shape {
        case .full:
            let edge = CGMutablePath()
            edge.move(to: CGPoint(x: bar.maxX, y: bar.minY))
            edge.addLine(to: CGPoint(x: bar.minX, y: bar.minY))
            return [Piece(path: CGPath(rect: bar, transform: nil), edge: edge, body: bar, radius: 0)]

        case .rounded:
            let edge = CGMutablePath()
            edge.move(to: CGPoint(x: bar.maxX, y: bar.minY - radius))
            addScreenCorners(to: edge, bar: bar, radius: radius)
            let path = CGMutablePath()
            path.move(to: CGPoint(x: bar.minX, y: bar.maxY))
            path.addLine(to: CGPoint(x: bar.maxX, y: bar.maxY))
            path.addLine(to: CGPoint(x: bar.maxX, y: bar.minY - radius))
            addScreenCorners(to: path, bar: bar, radius: radius)
            path.closeSubpath()
            return [Piece(path: path, edge: edge, body: bar, radius: 0)]

        case .floating, .split:
            let areas = t.shape == .split && islands.count == 2 ? islands : [bar]
            let dx = CGFloat(t.inset)
            let dy = min(dx / 2, 3)
            var result: [Piece] = []
            for area in areas {
                let rect = area.insetBy(dx: dx, dy: dy)
                guard rect.width > 4, rect.height > 4 else { continue }
                let r = min(radius, rect.height / 2, rect.width / 2)
                let path = roundedRect(rect, r)
                result.append(Piece(path: path, edge: path, body: rect, radius: r))
            }
            return result
        }
    }

    private static func roundedRect(_ rect: CGRect, _ radius: CGFloat) -> CGPath {
        let r = max(0, min(radius, rect.width / 2, rect.height / 2))
        return CGPath(roundedRect: rect, cornerWidth: r, cornerHeight: r, transform: nil)
    }

    /// Bottom edge with concave corners, from right to left.
    private static func addScreenCorners(to path: CGMutablePath, bar: CGRect, radius r: CGFloat) {
        path.addArc(center: CGPoint(x: bar.maxX - r, y: bar.minY - r), radius: r,
                    startAngle: 0, endAngle: .pi / 2, clockwise: false)
        path.addArc(center: CGPoint(x: bar.minX + r, y: bar.minY - r), radius: r,
                    startAngle: .pi / 2, endAngle: .pi, clockwise: false)
    }

    // MARK: Drawing

    static func draw(_ t: Theme, in ctx: CGContext, bar: CGRect,
                     islands: [CGRect] = [], maxOpacity: Double = 1) {
        for piece in pieces(t, bar: bar, islands: islands) {
            paint(t, min(t.opacity, maxOpacity), maxOpacity, piece, ctx)
        }
    }

    /// - Parameter strength: Tones down gloss and texture when drawing on top of the menu text.
    private static func paint(_ t: Theme, _ alpha: Double, _ strength: Double,
                              _ piece: Piece, _ ctx: CGContext) {
        let box = piece.path.boundingBox

        if t.shadow {
            // Outside the shape only, or the shadow would show through the fill.
            ctx.saveGState()
            ctx.addRect(box.insetBy(dx: -60, dy: -60))
            ctx.addPath(piece.path)
            ctx.clip(using: .evenOdd)
            ctx.setShadow(offset: CGSize(width: 0, height: -2), blur: 8,
                          color: CGColor(gray: 0, alpha: 0.45))
            ctx.addPath(piece.path)
            ctx.setFillColor(CGColor(gray: 0, alpha: 1))
            ctx.fillPath()
            ctx.restoreGState()
        }

        ctx.saveGState()
        ctx.addPath(piece.path)
        ctx.clip()

        fill(t, alpha, piece.body, box, ctx)
        texture(t.texture, strength, piece.body, ctx)
        if t.gloss > 0 { gloss(t, strength, piece, ctx) }

        if t.borderWidth > 0 {
            // Double width, because the outer half is clipped away.
            ctx.addPath(piece.edge)
            ctx.setLineWidth(CGFloat(t.borderWidth) * 2)
            ctx.setStrokeColor(t.borderColor.cgColor(alpha: 1))
            ctx.strokePath()
        }
        ctx.restoreGState()
    }

    private static func fill(_ t: Theme, _ alpha: Double, _ body: CGRect,
                             _ box: CGRect, _ ctx: CGContext) {
        let c1 = t.color1.cgColor(alpha: alpha)
        let c2 = t.color2.cgColor(alpha: alpha)
        switch t.fill {
        case .solid:
            ctx.setFillColor(c1)
            ctx.fill(box)
        case .horizontal:
            gradient(c1, c2, from: CGPoint(x: body.minX, y: body.maxY),
                     to: CGPoint(x: body.maxX, y: body.maxY), ctx)
        case .vertical:
            gradient(c1, c2, from: CGPoint(x: body.minX, y: body.maxY),
                     to: CGPoint(x: body.minX, y: body.minY), ctx)
        }
    }

    private static func gradient(_ a: CGColor, _ b: CGColor, from: CGPoint, to: CGPoint,
                                 _ ctx: CGContext) {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let g = CGGradient(colorsSpace: space, colors: [a, b] as CFArray,
                                 locations: [0, 1]) else { return }
        ctx.drawLinearGradient(g, start: from, end: to,
                               options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }

    private static func white(_ alpha: Double) -> CGColor {
        CGColor(srgbRed: 1, green: 1, blue: 1, alpha: alpha)
    }

    // MARK: Textures

    private static func texture(_ kind: BarTexture, _ strength: Double,
                                _ body: CGRect, _ ctx: CGContext) {
        switch kind {
        case .none:
            break

        case .pinstripes:
            ctx.setFillColor(CGColor(srgbRed: 0.25, green: 0.35, blue: 0.5, alpha: 0.085 * strength))
            var y = body.maxY - 4
            while y > body.minY - 2 {
                ctx.fill(CGRect(x: body.minX, y: y, width: body.width, height: 2))
                y -= 4
            }

        case .metal:
            var noise = Noise(state: 7)
            func scratch(_ rect: CGRect, _ amount: Double) {
                let v = Double(noise.next()) - 0.5
                ctx.setFillColor(CGColor(gray: v > 0 ? 1 : 0, alpha: abs(v) * amount * strength))
                ctx.fill(rect)
            }
            let count = Int(body.width / 60)
            var y = body.maxY - 0.5
            while y >= body.minY {
                scratch(CGRect(x: body.minX, y: y, width: body.width, height: 0.5), 0.16)
                for _ in 0..<count {
                    let x = body.minX + noise.next() * body.width
                    let w = 20 + noise.next() * 120
                    scratch(CGRect(x: x, y: y, width: w, height: 0.5), 0.22)
                }
                y -= 0.5
            }

        case .streaks:
            var noise = Noise(state: 11)
            let lean = body.height * 0.9
            var x = body.minX - 40
            while x < body.maxX {
                let w = 18 + noise.next() * 90
                let top = (0.10 + 0.14 * Double(noise.next())) * strength
                ctx.saveGState()
                ctx.move(to: CGPoint(x: x + lean, y: body.maxY))
                ctx.addLine(to: CGPoint(x: x + lean + w, y: body.maxY))
                ctx.addLine(to: CGPoint(x: x + w, y: body.minY))
                ctx.addLine(to: CGPoint(x: x, y: body.minY))
                ctx.closePath()
                ctx.clip()
                gradient(white(top), white(0.02 * strength),
                         from: CGPoint(x: x, y: body.maxY), to: CGPoint(x: x, y: body.minY), ctx)
                ctx.restoreGState()
                x += w + 30 + noise.next() * 170
            }
        }
    }

    // MARK: Gloss

    private static func gloss(_ t: Theme, _ strength: Double, _ piece: Piece, _ ctx: CGContext) {
        let body = piece.body
        let amount = t.gloss * strength
        let height = body.height * 0.48
        let middle = body.maxY - height

        ctx.saveGState()
        if piece.radius > 0 {
            let side = max(piece.radius * 0.35, 2)
            let reflex = CGRect(x: body.minX + side, y: middle,
                                width: body.width - side * 2, height: height - 1.5)
            ctx.addPath(roundedRect(reflex, piece.radius))
            ctx.clip()
        } else {
            ctx.clip(to: CGRect(x: body.minX, y: middle, width: body.width, height: height))
        }
        gradient(white(amount * 0.8), white(amount * 0.22),
                 from: CGPoint(x: body.minX, y: body.maxY),
                 to: CGPoint(x: body.minX, y: middle), ctx)
        ctx.restoreGState()

        ctx.saveGState()
        ctx.clip(to: CGRect(x: body.minX, y: body.minY,
                            width: body.width, height: middle - body.minY))
        gradient(white(0), white(amount * 0.38),
                 from: CGPoint(x: body.minX, y: middle),
                 to: CGPoint(x: body.minX, y: body.minY), ctx)
        ctx.restoreGState()

        ctx.addPath(piece.edge)
        ctx.setLineWidth(CGFloat(t.borderWidth + 1) * 2)
        ctx.setStrokeColor(white(amount * 0.6))
        ctx.strokePath()
    }
}
