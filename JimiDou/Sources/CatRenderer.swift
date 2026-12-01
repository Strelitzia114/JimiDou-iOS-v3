import UIKit

/// High-FPS CoreGraphics 2.5D Renderer (Matches Android CatRenderer.java visuals & clean faction rings)
final class CatRenderer {
    struct DayunTruck {
        var x: Float
        var laneY: Float
        var vx: Float
        var sealTimer: Float = 0.55
        var wheelDeg: Float = 0
        var fromLeft: Bool
        var hitDealt: Bool = false
        var targetIsEnemy: Bool
    }

    struct SonicWave {
        var x: Float
        var laneY: Float
        var screenY: Float
        var vx: Float
        var radius: Float
        var alpha: Float = 1.0
        var power: Float
        var color: UInt32
        var fromLeft: Bool
        var label: String?
        var piercing: Bool

        init(x: Float, laneY: Float, screenY: Float, vx: Float, power: Float, fromLeft: Bool, color: UInt32, label: String?, piercing: Bool) {
            self.x = x; self.laneY = laneY; self.screenY = screenY; self.vx = vx
            self.power = power; self.fromLeft = fromLeft; self.color = color
            self.label = label; self.piercing = piercing
            self.radius = 22 + 28 * power
        }
    }

    struct Shockwave {
        var x: Float
        var y: Float
        var radius: Float = 16
        var maxRadius: Float
        var alpha: Float = 1
        var color: UInt32
    }

    struct SlashEffect {
        var x: Float
        var y: Float
        var angleDeg: Float
        var scale: Float
        var life: Float = 0
        var maxLife: Float = 0.18
        var color: UInt32
        var facingRight: Bool
    }

    struct HitSpark {
        var x: Float
        var y: Float
        var vx: Float
        var vy: Float
        var size: Float
        var life: Float = 0
        var maxLife: Float = 0.28
        var color: UInt32
    }

    struct GroundCrack {
        var x: Float
        var y: Float
        var width: Float
        var alpha: Float = 1
    }

    struct FloatingBubble {
        var x: Float
        var y: Float
        var vy: Float = -48
        var life: Float = 0
        var maxLife: Float = 0.68
        var scale: Float
        var text: String
        var bgColor: UInt32
        var textColor: UInt32

        init(x: Float, y: Float, text: String, bgColor: UInt32, textColor: UInt32, scale: Float) {
            self.x = x; self.y = y; self.text = text
            self.bgColor = bgColor; self.textColor = textColor; self.scale = scale * 0.88
        }
    }

    static func laneToScreenY(_ laneY: Float, h: Float) -> Float {
        h * (0.58 + laneY * 0.24)
    }

    static func laneScale(_ laneY: Float) -> Float {
        0.88 + laneY * 0.20
    }

    private var cachedBg: UIImage?
    private var cachedW: Int = -1
    private var cachedH: Int = -1
    private var cachedStage: Int = -1

    private func ensureBackgroundCache(w: Int, h: Int, stageIndex: Int) {
        if cachedBg != nil && cachedW == w && cachedH == h && cachedStage == stageIndex { return }
        cachedW = w; cachedH = h; cachedStage = stageIndex

        let bgNum = stageIndex >= 8 ? 5 : ((max(0, stageIndex) % 4) + 1)
        let imgName = "bg_stage_\(bgNum)"
        let raw = UIImage(named: imgName) ?? Bundle.main.url(forResource: imgName, withExtension: "webp").flatMap { UIImage(contentsOfFile: $0.path) }

        let size = CGSize(width: w, height: h)
        UIGraphicsBeginImageContextWithOptions(size, true, 1.0)
        guard let ctx = UIGraphicsGetCurrentContext() else { return }

        if let raw = raw {
            let srcAspect = raw.size.width / raw.size.height
            let dstAspect = CGFloat(w) / CGFloat(h)
            var drawRect = CGRect(origin: .zero, size: size)
            if dstAspect > srcAspect {
                let scaledH = CGFloat(w) / srcAspect
                drawRect = CGRect(x: 0, y: (CGFloat(h) - scaledH) * 0.5, width: CGFloat(w), height: scaledH)
            } else {
                let scaledW = CGFloat(h) * srcAspect
                drawRect = CGRect(x: (CGFloat(w) - scaledW) * 0.5, y: 0, width: scaledW, height: CGFloat(h))
            }
            raw.draw(in: drawRect)
        } else {
            ctx.setFillColor(uiColor(0xFF151822).cgColor)
            ctx.fill(CGRect(origin: .zero, size: size))
        }

        // Arena dim so foreground cats & FX pop cleanly
        ctx.setFillColor(uiColor(0x460B0E14).cgColor)
        ctx.fill(CGRect(origin: .zero, size: size))

        cachedBg = UIGraphicsGetImageFromCurrentImageContext()
        UIGraphicsEndImageContext()
    }

    func drawStageBackground(_ ctx: CGContext, w: Int, h: Int, stageIndex: Int, superDim: Float) {
        ensureBackgroundCache(w: w, h: h, stageIndex: stageIndex)
        cachedBg?.draw(in: CGRect(x: 0, y: 0, width: w, height: h))
        if superDim > 0.01 {
            let a = UInt32(superDim * 175) << 24
            ctx.setFillColor(uiColor(a | 0x00080A12).cgColor)
            ctx.fill(CGRect(x: -40, y: -40, width: w + 80, height: h + 80))
        }
    }

    func drawGroundCracks(_ ctx: CGContext, cracks: [GroundCrack]) {
        for gc in cracks {
            let a = UInt32(max(0, min(1, gc.alpha)) * 210) << 24
            ctx.setStrokeColor(uiColor(a | 0x000B0D12).cgColor)
            ctx.setLineWidth(4)
            ctx.setLineCap(.round)
            let x = CGFloat(gc.x), y = CGFloat(gc.y), w = CGFloat(gc.width)
            ctx.move(to: CGPoint(x: x - w * 0.5, y: y + 3))
            ctx.addLine(to: CGPoint(x: x - w * 0.15, y: y + 11))
            ctx.addLine(to: CGPoint(x: x + w * 0.22, y: y + 4))
            ctx.addLine(to: CGPoint(x: x + w * 0.5, y: y + 13))
            ctx.strokePath()
        }
    }

    func drawCat(_ ctx: CGContext, cat: CatFighter, w: Float, h: Float, baseU: Float,
                 showBadge: Bool, isFriendly: Bool, badgeLabel: String) {
        let px = CGFloat(cat.x * w)
        let footY = CGFloat(Self.laneToScreenY(cat.y, h: h))
        let depthScale = Self.laneScale(cat.y)
        let u = CGFloat(baseU * depthScale)
        let py = footY - CGFloat(cat.z) * u * 2.0

        // Afterimages
        for ai in cat.afterimages {
            ctx.saveGState()
            let ax = CGFloat(ai.x * w)
            let ay = CGFloat(Self.laneToScreenY(ai.y, h: h)) - CGFloat(ai.z) * u * 2.0
            ctx.translateBy(x: ax, y: ay - u * 0.50)
            ctx.rotate(by: CGFloat(ai.rollDeg) * .pi / 180)
            let alpha = UInt32(max(0, min(1, ai.alpha)) * 56) << 24
            ctx.setFillColor(uiColor((ai.tint & 0x00FFFFFF) | alpha).cgColor)
            let r = u * 0.45 * CGFloat(cat.scale)
            ctx.fillEllipse(in: CGRect(x: -r, y: -r, width: r * 2, height: r * 2))
            ctx.restoreGState()
        }

        // Ground shadow + Faction ring
        let shadowScale = CGFloat(max(0.42, 1 - cat.z * 0.68))
        let ringRx = u * 0.92 * shadowScale * CGFloat(cat.scale)
        let ringRy = u * 0.16 * shadowScale * CGFloat(cat.scale)
        var ovalRect = CGRect(x: px - ringRx, y: footY - ringRy, width: ringRx * 2, height: ringRy * 2)
        ctx.setFillColor(uiColor(0x60000000).cgColor)
        ctx.fillEllipse(in: ovalRect)

        let factionCol: UInt32 = isFriendly ? 0xFF38D9E8 : 0xFFE84855
        if showBadge {
            if isFriendly {
                ovalRect = ovalRect.insetBy(dx: -u * 0.14, dy: -u * 0.05)
                ctx.setFillColor(uiColor(0x2838D9E8).cgColor)
                ctx.fillEllipse(in: ovalRect)
                ctx.setStrokeColor(uiColor(0xFF38D9E8).cgColor)
                ctx.setLineWidth(max(3.2, u * 0.044))
                ctx.strokeEllipse(in: ovalRect)
                ovalRect = ovalRect.insetBy(dx: -u * 0.10, dy: -u * 0.035)
                ctx.setStrokeColor(uiColor(0x6638D9E8).cgColor)
                ctx.setLineWidth(max(1.8, u * 0.020))
                ctx.strokeEllipse(in: ovalRect)
            } else {
                ovalRect = ovalRect.insetBy(dx: -u * 0.06, dy: -u * 0.025)
                ctx.setStrokeColor(uiColor(0xAAE84855).cgColor)
                ctx.setLineWidth(max(2.0, u * 0.026))
                ctx.strokeEllipse(in: ovalRect)
            }
        }

        var (bodyColor, patchColor, secondPatch, eyeColor, noseColor) = breedPalette(cat.breed)
        if cat.hitFlash > 0.2 {
            bodyColor = blendColor(bodyColor, 0xFFFFFFFF, ratio: cat.hitFlash * 0.75)
        }

        ctx.saveGState()
        let dir: CGFloat = cat.facingRight ? 1 : -1
        ctx.translateBy(x: px, y: py)
        ctx.scaleBy(x: dir * CGFloat(cat.scale), y: CGFloat(cat.scale))

        if cat.state == .roll {
            ctx.translateBy(x: 0, y: -u * 0.44)
            ctx.rotate(by: CGFloat(cat.rollDeg) * .pi / 180)
            let r = u * 0.42
            ctx.setFillColor(uiColor(bodyColor).cgColor)
            ctx.fillEllipse(in: CGRect(x: -r, y: -r, width: r * 2, height: r * 2))
            ctx.setFillColor(uiColor(patchColor).cgColor)
            ctx.move(to: .zero)
            ctx.addArc(center: .zero, radius: r, startAngle: -40 * .pi / 180, endAngle: 110 * .pi / 180, clockwise: false)
            ctx.closePath()
            ctx.fillPath()
            ctx.setStrokeColor(uiColor(factionCol).cgColor)
            ctx.setLineWidth(u * 0.055)
            ctx.addArc(center: .zero, radius: r, startAngle: 0, endAngle: 240 * .pi / 180, clockwise: false)
            ctx.strokePath()
            ctx.restoreGState()
            if showBadge { drawOverheadBadge(ctx, cx: px, topY: py - u * 1.15 * CGFloat(cat.scale), u: u, accent: factionCol, label: badgeLabel) }
            return
        }

        ctx.rotate(by: CGFloat(cat.tiltDeg) * .pi / 180)
        let sq = CGFloat(cat.squashY)
        ctx.scaleBy(x: 1 / sqrt(sq), y: sq)

        let arch = CGFloat(cat.backArch)
        let legH = u * (0.48 + 0.24 * arch)
        let hipX = -u * (0.58 - 0.18 * arch)
        let shoulderX = u * (0.36 - 0.08 * arch)
        let hipY = -legH
        let shoulderY = -legH - u * 0.04
        let archPeakY = -legH - u * (0.34 + 0.40 * arch)
        let bellyArchY = -legH + u * (0.04 - 0.32 * arch)

        // Tail
        let tailWag = CGFloat(sin(cat.tailPhase)) * (0.22 + 0.25 * arch)
        ctx.setStrokeColor(uiColor(cat.breed == .blackCat ? 0xFF282D3A : patchColor).cgColor)
        ctx.setLineWidth(u * (0.13 + 0.14 * arch))
        ctx.setLineCap(.round)
        ctx.move(to: CGPoint(x: hipX - u * 0.10, y: hipY - u * 0.14))
        if arch > 0.45 {
            ctx.addCurve(to: CGPoint(x: hipX - u * (0.45 - 0.20 * tailWag), y: hipY - u * 0.35),
                         control1: CGPoint(x: hipX - u * 0.48, y: hipY - u * 0.72),
                         control2: CGPoint(x: hipX - u * (0.68 + 0.12 * tailWag), y: hipY - u * 0.92))
        } else {
            ctx.addCurve(to: CGPoint(x: hipX - u * (0.56 - 0.22 * tailWag), y: hipY - u * 0.95),
                         control1: CGPoint(x: hipX - u * 0.45, y: hipY - u * 0.18),
                         control2: CGPoint(x: hipX - u * (0.72 + 0.14 * tailWag), y: hipY - u * 0.68))
        }
        ctx.strokePath()

        // Far legs
        let walkSwing: CGFloat = cat.state == .walk ? CGFloat(sin(cat.walkPhase)) * 26 : 0
        let farLegCol = blendColor(bodyColor, 0xFF000000, ratio: 0.16)
        drawLeg(ctx, x: hipX + u * 0.08, y: hipY + u * 0.04, len: legH, thick: u * 0.13, angleDeg: -walkSwing, col: farLegCol)
        drawLeg(ctx, x: shoulderX - u * 0.08, y: shoulderY + u * 0.04, len: legH, thick: u * 0.12, angleDeg: walkSwing, col: farLegCol)

        // Torso
        ctx.beginPath()
        ctx.move(to: CGPoint(x: hipX - u * 0.18, y: hipY + u * 0.02))
        ctx.addCurve(to: CGPoint(x: shoulderX + u * 0.16, y: shoulderY - u * 0.12),
                     control1: CGPoint(x: hipX - u * 0.12, y: archPeakY),
                     control2: CGPoint(x: shoulderX + u * 0.04, y: archPeakY))
        ctx.addQuadCurve(to: CGPoint(x: shoulderX + u * 0.02, y: shoulderY + u * 0.16),
                         control: CGPoint(x: shoulderX + u * 0.22, y: shoulderY + u * 0.14))
        ctx.addCurve(to: CGPoint(x: hipX - u * 0.18, y: hipY + u * 0.02),
                     control1: CGPoint(x: shoulderX - u * 0.12, y: bellyArchY),
                     control2: CGPoint(x: hipX + u * 0.16, y: bellyArchY))
        ctx.closePath()
        ctx.setFillColor(uiColor(bodyColor).cgColor)
        ctx.fillPath()

        // Markings
        ctx.setFillColor(uiColor(patchColor).cgColor)
        if cat.breed == .cowCat {
            let mx = (hipX + shoulderX) * 0.5
            let my = (archPeakY + bellyArchY) * 0.45
            ctx.fillEllipse(in: CGRect(x: mx - u * 0.29, y: my - u * 0.19, width: u * 0.38, height: u * 0.38))
            ctx.fillEllipse(in: CGRect(x: mx + u * 0.01, y: my - u * 0.09, width: u * 0.26, height: u * 0.26))
        } else if cat.breed == .calicoCat {
            let mx = (hipX + shoulderX) * 0.5
            let my = (archPeakY + bellyArchY) * 0.45
            ctx.fillEllipse(in: CGRect(x: mx - u * 0.32, y: my - u * 0.22, width: u * 0.40, height: u * 0.40))
            ctx.setFillColor(uiColor(secondPatch).cgColor)
            ctx.fillEllipse(in: CGRect(x: mx - u * 0.03, y: my - u * 0.13, width: u * 0.32, height: u * 0.32))
        } else if cat.breed == .tabbyCat || cat.breed == .maodieOrange {
            ctx.setStrokeColor(uiColor(patchColor).cgColor)
            ctx.setLineWidth(u * 0.052)
            for i in 0..<4 {
                let sx = hipX + (shoulderX - hipX) * (0.24 + CGFloat(i) * 0.17)
                ctx.move(to: CGPoint(x: sx, y: archPeakY + u * 0.16))
                ctx.addLine(to: CGPoint(x: sx + u * 0.03, y: bellyArchY - u * 0.04))
                ctx.strokePath()
            }
        }

        // Near legs / attack paw
        drawLeg(ctx, x: hipX - u * 0.06, y: hipY + u * 0.04, len: legH, thick: u * 0.14, angleDeg: walkSwing, col: bodyColor)
        if cat.state == .melee1 || cat.state == .melee2 || cat.state == .airSlash || cat.state == .ultimate {
            drawLeg(ctx, x: shoulderX + u * 0.06, y: shoulderY + u * 0.02, len: u * 0.72, thick: u * 0.13, angleDeg: -84, col: bodyColor)
        } else if cat.state == .melee3 {
            drawLeg(ctx, x: shoulderX + u * 0.06, y: shoulderY + u * 0.02, len: u * 0.74, thick: u * 0.13, angleDeg: -124, col: bodyColor)
        } else if cat.state == .slamLeap {
            drawLeg(ctx, x: shoulderX + u * 0.06, y: shoulderY + u * 0.02, len: u * 0.64, thick: u * 0.14, angleDeg: -112, col: bodyColor)
        } else if cat.state == .slamImpact {
            drawLeg(ctx, x: shoulderX + u * 0.08, y: shoulderY + u * 0.04, len: u * 0.60, thick: u * 0.14, angleDeg: 34, col: bodyColor)
        } else {
            drawLeg(ctx, x: shoulderX + u * 0.04, y: shoulderY + u * 0.04, len: legH, thick: u * 0.13, angleDeg: -walkSwing, col: bodyColor)
        }

        // Head
        let hx = shoulderX + u * (0.30 - 0.05 * arch)
        let hy = shoulderY - u * (0.28 - 0.06 * arch)
        let headR = u * (cat.breed == .maodieOrange ? 0.44 : 0.39)
        let earAngle = CGFloat(cat.earFlatten) * 64
        drawEar(ctx, x: hx - headR * 0.42, y: hy - headR * 0.66, size: u * 0.24, angleDeg: -14 - earAngle, color: patchColor)
        drawEar(ctx, x: hx + headR * 0.28, y: hy - headR * 0.68, size: u * 0.24, angleDeg: 10 - earAngle * 0.85,
                color: cat.breed == .calicoCat ? secondPatch : patchColor)

        let headRect = CGRect(x: hx - headR * 1.06, y: hy - headR * 0.94, width: headR * 2.12, height: headR * 1.84)
        ctx.setFillColor(uiColor(bodyColor).cgColor)
        ctx.fillEllipse(in: headRect)

        // Eye
        let ex = hx + headR * 0.40
        let ey = hy - headR * 0.12
        ctx.setFillColor(uiColor(eyeColor).cgColor)
        ctx.fillEllipse(in: CGRect(x: ex - u * 0.115, y: ey - u * 0.09, width: u * 0.23, height: u * 0.18))
        ctx.setFillColor(uiColor(0xFF111319).cgColor)
        ctx.fillEllipse(in: CGRect(x: ex - u * 0.032, y: ey - u * 0.075, width: u * 0.08, height: u * 0.15))
        ctx.setStrokeColor(uiColor(patchColor).cgColor)
        ctx.setLineWidth(u * 0.052)
        ctx.move(to: CGPoint(x: ex - u * 0.12, y: ey - u * 0.13))
        ctx.addLine(to: CGPoint(x: ex + u * 0.13, y: ey - u * 0.05))
        ctx.strokePath()

        // Nose & Mouth
        ctx.setFillColor(uiColor(noseColor).cgColor)
        ctx.fillEllipse(in: CGRect(x: hx + headR * 0.82 - u * 0.052, y: hy + headR * 0.12 - u * 0.052, width: u * 0.104, height: u * 0.104))

        let mx = hx + headR * 0.68
        let my = hy + headR * 0.34
        if cat.jawOpen > 0.12 {
            let mh = u * 0.21 * CGFloat(cat.jawOpen)
            let mw = u * (0.14 + 0.07 * CGFloat(cat.jawOpen))
            ctx.setFillColor(uiColor(0xFFC9444A).cgColor)
            ctx.fillEllipse(in: CGRect(x: mx - mw, y: my - mh * 0.45, width: mw * 2, height: mh * 1.45))
        }

        if cat.superArmorTimer > 0 {
            let sr = u * 1.05
            ctx.setFillColor(uiColor(0x28FFD166).cgColor)
            ctx.fillEllipse(in: CGRect(x: -sr, y: -u * 0.64 - sr, width: sr * 2, height: sr * 2))
            ctx.setStrokeColor(uiColor(0xEEFFD166).cgColor)
            ctx.setLineWidth(u * 0.055)
            ctx.strokeEllipse(in: CGRect(x: -sr, y: -u * 0.64 - sr, width: sr * 2, height: sr * 2))
        }

        ctx.restoreGState()

        if showBadge {
            let topY = py - u * (1.42 + 0.30 * arch) * CGFloat(cat.scale)
            let lbl = cat.superArmorTimer > 0 ? "\(badgeLabel) · 霸体" : badgeLabel
            drawOverheadBadge(ctx, cx: px, topY: topY, u: u, accent: cat.superArmorTimer > 0 ? 0xFFFFD166 : factionCol, label: lbl)
        }
    }

    func drawCatPortrait(_ ctx: CGContext, cat: CatFighter, cx: CGFloat, cy: CGFloat, u: CGFloat) {
        let (bodyColor, patchColor, secondPatch, eyeColor, noseColor) = breedPalette(cat.breed)
        ctx.saveGState()
        ctx.translateBy(x: cx, y: cy)
        ctx.scaleBy(x: cat.facingRight ? 1 : -1, y: 1)
        let headR = u * (cat.breed == .maodieOrange ? 0.44 : 0.39)
        drawEar(ctx, x: -headR * 0.42, y: -headR * 0.66, size: u * 0.26, angleDeg: -68, color: patchColor)
        drawEar(ctx, x: headR * 0.28, y: -headR * 0.68, size: u * 0.26, angleDeg: -45, color: cat.breed == .calicoCat ? secondPatch : patchColor)

        ctx.setFillColor(uiColor(bodyColor).cgColor)
        ctx.fillEllipse(in: CGRect(x: -headR * 1.06, y: -headR * 0.94, width: headR * 2.12, height: headR * 1.84))

        let ex = headR * 0.40, ey = -headR * 0.12
        ctx.setFillColor(uiColor(eyeColor).cgColor)
        ctx.fillEllipse(in: CGRect(x: ex - u * 0.125, y: ey - u * 0.095, width: u * 0.25, height: u * 0.19))
        ctx.setFillColor(uiColor(0xFF111319).cgColor)
        ctx.fillEllipse(in: CGRect(x: ex - u * 0.03, y: ey - u * 0.08, width: u * 0.075, height: u * 0.16))

        ctx.setFillColor(uiColor(noseColor).cgColor)
        ctx.fillEllipse(in: CGRect(x: headR * 0.82 - u * 0.054, y: headR * 0.12 - u * 0.054, width: u * 0.108, height: u * 0.108))
        ctx.setFillColor(uiColor(0xFFC9444A).cgColor)
        ctx.fillEllipse(in: CGRect(x: headR * 0.48, y: headR * 0.24, width: headR * 0.42, height: headR * 0.38))
        ctx.restoreGState()
    }

    private func drawOverheadBadge(_ ctx: CGContext, cx: CGFloat, topY: CGFloat, u: CGFloat, accent: UInt32, label: String) {
        let isFriendly = label.hasPrefix("我方")
        let ts = u * (isFriendly ? 0.22 : 0.18)
        let font = UIFont.boldSystemFont(ofSize: ts)
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: uiColor(isFriendly ? 0xFF0B1117 : accent)]
        let size = (label as NSString).size(withAttributes: attrs)
        let padX = u * 0.13, padY = u * 0.07
        let rect = CGRect(x: cx - size.width * 0.5 - padX, y: topY - size.height - padY * 1.2, width: size.width + padX * 2, height: size.height + padY * 1.2)

        let path = UIBezierPath(roundedRect: rect, cornerRadius: u * 0.09)
        uiColor(isFriendly ? accent : 0xCC111319).setFill()
        path.fill()
        uiColor(accent).setStroke()
        path.lineWidth = max(1.8, u * 0.022)
        path.stroke()
        (label as NSString).draw(at: CGPoint(x: cx - size.width * 0.5, y: rect.minY + padY * 0.5), withAttributes: attrs)

        ctx.setFillColor(uiColor(accent).cgColor)
        ctx.move(to: CGPoint(x: cx - u * 0.075, y: topY + u * 0.02))
        ctx.addLine(to: CGPoint(x: cx + u * 0.075, y: topY + u * 0.02))
        ctx.addLine(to: CGPoint(x: cx, y: topY + u * 0.13))
        ctx.closePath()
        ctx.fillPath()
    }

    private func drawLeg(_ ctx: CGContext, x: CGFloat, y: CGFloat, len: CGFloat, thick: CGFloat, angleDeg: CGFloat, col: UInt32) {
        ctx.saveGState()
        ctx.translateBy(x: x, y: y)
        ctx.rotate(by: angleDeg * .pi / 180)
        uiColor(col).setFill()
        UIBezierPath(roundedRect: CGRect(x: -thick * 0.55, y: -thick * 0.2, width: thick * 1.1, height: len + thick * 0.2), cornerRadius: thick * 0.45).fill()
        ctx.fillEllipse(in: CGRect(x: -thick * 0.52, y: len - thick * 0.55, width: thick * 1.37, height: thick * 0.67))
        ctx.restoreGState()
    }

    private func drawEar(_ ctx: CGContext, x: CGFloat, y: CGFloat, size: CGFloat, angleDeg: CGFloat, color: UInt32) {
        ctx.saveGState()
        ctx.translateBy(x: x, y: y)
        ctx.rotate(by: angleDeg * .pi / 180)
        ctx.setFillColor(uiColor(color).cgColor)
        ctx.move(to: CGPoint(x: -size * 0.52, y: size * 0.34))
        ctx.addLine(to: CGPoint(x: 0, y: -size * 0.84))
        ctx.addLine(to: CGPoint(x: size * 0.52, y: size * 0.34))
        ctx.closePath()
        ctx.fillPath()
        ctx.restoreGState()
    }

    func drawDayunTrucks(_ ctx: CGContext, trucks: [DayunTruck], w: Float, h: Float, baseU: Float) {
        for tr in trucks {
            let footY = CGFloat(Self.laneToScreenY(tr.laneY, h: h))
            let u = CGFloat(baseU * Self.laneScale(tr.laneY))

            ctx.saveGState()
            ctx.translateBy(x: CGFloat(tr.x), y: footY)
            ctx.scaleBy(x: tr.fromLeft ? 1 : -1, y: 1)

            // Trailer
            uiColor(0xFFDDE3EC).setFill()
            UIBezierPath(roundedRect: CGRect(x: -u * 1.90, y: -u * 1.85, width: u * 2.28, height: u * 1.43), cornerRadius: u * 0.08).fill()
            uiColor(0xFF1D5FD6).setFill()
            ctx.fill(CGRect(x: -u * 1.88, y: -u * 1.25, width: u * 2.24, height: u * 0.33))

            // Cab
            uiColor(0xFF1A56C4).setFill()
            UIBezierPath(roundedRect: CGRect(x: u * 0.44, y: -u * 1.72, width: u * 1.26, height: u * 1.34), cornerRadius: u * 0.14).fill()
            uiColor(0xFF8ED8F8).setFill()
            UIBezierPath(roundedRect: CGRect(x: u * 0.96, y: -u * 1.56, width: u * 0.66, height: u * 0.54), cornerRadius: u * 0.08).fill()

            // Wheels
            let wheelXs: [CGFloat] = [-u * 1.38, -u * 0.42, u * 1.18]
            for wx in wheelXs {
                uiColor(0xFF14161D).setFill()
                ctx.fillEllipse(in: CGRect(x: wx - u * 0.28, y: -u * 0.56, width: u * 0.56, height: u * 0.56))
                uiColor(0xFF9EA8BA).setFill()
                ctx.fillEllipse(in: CGRect(x: wx - u * 0.13, y: -u * 0.41, width: u * 0.26, height: u * 0.26))
            }
            ctx.restoreGState()
        }
    }

    func drawEffects(_ ctx: CGContext, waves: [SonicWave], shocks: [Shockwave],
                     slashes: [SlashEffect], sparks: [HitSpark], bubbles: [FloatingBubble], u: Float) {
        let cu = CGFloat(u)
        for sl in slashes {
            let p = CGFloat(sl.life / sl.maxLife)
            let a = UInt32((1 - p) * 255) << 24
            ctx.saveGState()
            ctx.translateBy(x: CGFloat(sl.x), y: CGFloat(sl.y))
            ctx.scaleBy(x: sl.facingRight ? 1 : -1, y: 1)
            ctx.rotate(by: CGFloat(sl.angleDeg) * .pi / 180)
            ctx.setStrokeColor(uiColor((sl.color & 0x00FFFFFF) | a).cgColor)
            let r = cu * (0.65 + 0.16 * p) * CGFloat(sl.scale)
            ctx.setLineWidth(cu * (0.07 - 0.038 * p))
            ctx.addArc(center: .zero, radius: r, startAngle: -58 * .pi / 180, endAngle: 58 * .pi / 180, clockwise: false)
            ctx.strokePath()
            ctx.restoreGState()
        }

        for sp in sparks {
            let p = CGFloat(sp.life / sp.maxLife)
            let a = UInt32((1 - p) * 255) << 24
            ctx.setStrokeColor(uiColor((sp.color & 0x00FFFFFF) | a).cgColor)
            ctx.setLineWidth(CGFloat(sp.size) * (1 - p * 0.5))
            ctx.move(to: CGPoint(x: CGFloat(sp.x), y: CGFloat(sp.y)))
            ctx.addLine(to: CGPoint(x: CGFloat(sp.x - sp.vx * 0.032), y: CGFloat(sp.y - sp.vy * 0.032)))
            ctx.strokePath()
        }

        for wv in waves {
            let a = UInt32(max(0, min(1, wv.alpha)) * 255) << 24
            ctx.setStrokeColor(uiColor((wv.color & 0x00FFFFFF) | a).cgColor)
            ctx.setLineWidth(cu * (0.06 + 0.075 * CGFloat(wv.power)))
            let s: CGFloat = wv.fromLeft ? -58 : 122
            let e: CGFloat = wv.fromLeft ? 58 : 238
            ctx.addArc(center: CGPoint(x: CGFloat(wv.x), y: CGFloat(wv.screenY)), radius: CGFloat(wv.radius),
                       startAngle: s * .pi / 180, endAngle: e * .pi / 180, clockwise: false)
            ctx.strokePath()
        }

        for sh in shocks {
            let a = UInt32(max(0, min(1, sh.alpha)) * 235) << 24
            ctx.setStrokeColor(uiColor((sh.color & 0x00FFFFFF) | a).cgColor)
            ctx.setLineWidth(cu * 0.09 * CGFloat(sh.alpha))
            let r = CGFloat(sh.radius)
            ctx.strokeEllipse(in: CGRect(x: CGFloat(sh.x) - r, y: CGFloat(sh.y) - r * 0.24, width: r * 2, height: r * 0.48))
        }

        for b in bubbles {
            let p = b.life / b.maxLife
            let alpha = p < 0.72 ? 1.0 : (1.0 - p) / 0.28
            let a = UInt32(max(0, min(1, alpha)) * 242) << 24
            let ts = cu * 0.24 * CGFloat(b.scale)
            let font = UIFont.boldSystemFont(ofSize: ts)
            let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: uiColor((b.textColor & 0x00FFFFFF) | a)]
            let sz = (b.text as NSString).size(withAttributes: attrs)
            let padX = cu * 0.16 * CGFloat(b.scale), padY = cu * 0.08 * CGFloat(b.scale)
            let rect = CGRect(x: CGFloat(b.x) - sz.width * 0.5 - padX, y: CGFloat(b.y) - sz.height - padY, width: sz.width + padX * 2, height: sz.height + padY * 2)
            uiColor((b.bgColor & 0x00FFFFFF) | a).setFill()
            UIBezierPath(roundedRect: rect, cornerRadius: cu * 0.12).fill()
            (b.text as NSString).draw(at: CGPoint(x: CGFloat(b.x) - sz.width * 0.5, y: rect.minY + padY * 0.8), withAttributes: attrs)
        }
    }

    private func breedPalette(_ breed: CatFighter.Breed) -> (UInt32, UInt32, UInt32, UInt32, UInt32) {
        switch breed {
        case .cowCat:       return (0xFFF4F1EA, 0xFF1A1E28, 0, 0xFFF5B83D, 0xFFE5878B)
        case .tabbyCat:     return (0xFF917D69, 0xFF332B24, 0, 0xFF9BE05C, 0xFFC97B74)
        case .blackCat:     return (0xFF20242E, 0xFF0E1016, 0, 0xFF52F278, 0xFF4C4E5A)
        case .calicoCat:    return (0xFFF8F4EC, 0xFFE6832E, 0xFF22242C, 0xFFF5B83D, 0xFFE88D96)
        case .maodieOrange: return (0xFFEA9B4C, 0xFFB3601C, 0, 0xFFFDE055, 0xFFE58282)
        case .cougarBoss:   return (0xFFC99968, 0xFF4D321E, 0, 0xFFFFBA35, 0xFF5D3A32)
        }
    }

    private func blendColor(_ c1: UInt32, _ c2: UInt32, ratio: Float) -> UInt32 {
        let inv = 1 - ratio
        let r = UInt32(Float((c1 >> 16) & 0xFF) * inv + Float((c2 >> 16) & 0xFF) * ratio)
        let g = UInt32(Float((c1 >> 8) & 0xFF) * inv + Float((c2 >> 8) & 0xFF) * ratio)
        let b = UInt32(Float(c1 & 0xFF) * inv + Float(c2 & 0xFF) * ratio)
        return 0xFF000000 | (r << 16) | (g << 8) | b
    }

    private func uiColor(_ argb: UInt32) -> UIColor {
        UIColor(red: CGFloat((argb >> 16) & 0xFF) / 255,
                green: CGFloat((argb >> 8) & 0xFF) / 255,
                blue: CGFloat(argb & 0xFF) / 255,
                alpha: CGFloat((argb >> 24) & 0xFF) / 255)
    }
}
