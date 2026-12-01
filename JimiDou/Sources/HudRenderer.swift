import UIKit

/// Modular iOS UI & HUD Renderer (Matches Android HudRenderer.java + Ultimate Cut-in)
final class HudRenderer {
    static let iconClaw = 1, iconLaoWu = 2, iconSlam = 3, iconUlt = 4
    static let iconHeal = 5, iconTruck = 6, iconHiss = 7, iconRoll = 8, iconJump = 9

    static let colInkBg: UInt32     = 0xE6111319
    static let colSurface: UInt32   = 0xCC1A1E29
    static let colSurfaceHi: UInt32 = 0xE6242A38
    static let colHairline: UInt32  = 0x38F4EFE6
    static let colParchment: UInt32 = 0xFFF4EFE6
    static let colMutedText: UInt32 = 0x99F4EFE6
    static let colAmber: UInt32     = 0xFFF5A623
    static let colCyan: UInt32      = 0xFF38D9E8
    static let colVermilion: UInt32 = 0xFFE84855
    static let colEmerald: UInt32   = 0xFF52E58C

    func drawTitleOverlay(_ ctx: CGContext, w: CGFloat, h: CGFloat, fps: Int,
                          btnArcade: CGRect, btnLan: CGRect, btnTraining: CGRect,
                          btnPrevChar: CGRect, btnNextChar: CGRect, selectedCat: CatFighter) {
        uiColor(0x520D1017).setFill()
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))

        drawCenteredText("2.5D FELINE STANDOFF · iOS/ANDROID CROSS-PLAY · \(fps) FPS",
                         cx: w * 0.5, y: h * 0.11, size: h * 0.025, color: Self.colAmber, mono: true)
        drawCenteredText("基米斗", cx: w * 0.5, y: h * 0.24, size: h * 0.145, color: Self.colParchment, mono: false)

        let pillW = min(w * 0.44, h * 0.85), pillH = h * 0.115
        let pillRect = CGRect(x: w * 0.5 - pillW * 0.5, y: h * 0.56, width: pillW, height: pillH)
        let path = UIBezierPath(roundedRect: pillRect, cornerRadius: h * 0.018)
        uiColor(Self.colSurface).setFill(); path.fill()
        uiColor(Self.colHairline).setStroke(); path.lineWidth = 1.5; path.stroke()

        drawCenteredText("\(selectedCat.name) · \(selectedCat.title)",
                         cx: w * 0.5, y: pillRect.minY + pillH * 0.34, size: h * 0.036, color: Self.colAmber, mono: false)
        drawCenteredText(selectedCat.traitDesc,
                         cx: w * 0.5, y: pillRect.minY + pillH * 0.72, size: h * 0.023, color: Self.colMutedText, mono: false)

        drawMinimalChip(btnPrevChar, label: "◀", bg: Self.colSurfaceHi, fg: Self.colParchment, textSize: h * 0.036)
        drawMinimalChip(btnNextChar, label: "▶", bg: Self.colSurfaceHi, fg: Self.colParchment, textSize: h * 0.036)

        drawInstrumentCard(btnLan, title: "好友联机", sub: "安卓/iOS 同局域网对战", primary: true, accent: Self.colCyan, h: h)
        drawInstrumentCard(btnArcade, title: "人机闯关", sub: "九关猫科霸主", primary: false, accent: Self.colAmber, h: h)
        drawInstrumentCard(btnTraining, title: "自由练招", sub: "木桩 / 弹反特训", primary: false, accent: Self.colParchment, h: h)
    }

    func drawLanLobbyOverlay(_ ctx: CGContext, w: CGFloat, h: CGFloat, lanStatusText: String,
                             btnBack: CGRect, btnLanHost: CGRect, btnLanAutoJoin: CGRect, btnLanIpJoin: CGRect,
                             btnPrevChar: CGRect, btnNextChar: CGRect, selectedCat: CatFighter) {
        uiColor(Self.colInkBg).setFill()
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        drawMinimalChip(btnBack, label: "← 返回", bg: Self.colSurface, fg: Self.colParchment, textSize: h * 0.031)

        drawCenteredText("ANDROID ↔ iOS WI-FI / HOTSPOT P2P", cx: w * 0.5, y: h * 0.14, size: h * 0.025, color: Self.colCyan, mono: true)
        drawCenteredText("好友联机对打", cx: w * 0.5, y: h * 0.22, size: h * 0.085, color: Self.colParchment, mono: false)

        let box = CGRect(x: w * 0.20, y: h * 0.32, width: w * 0.60, height: h * 0.095)
        let path = UIBezierPath(roundedRect: box, cornerRadius: h * 0.016)
        uiColor(Self.colSurface).setFill(); path.fill()
        uiColor(Self.colHairline).setStroke(); path.lineWidth = 1.5; path.stroke()
        drawCenteredText(lanStatusText, cx: w * 0.5, y: box.midY, size: h * 0.029, color: Self.colAmber, mono: true)

        drawCenteredText("出战猫咪：\(selectedCat.name)（\(selectedCat.traitDesc)）",
                         cx: w * 0.5, y: h * 0.48, size: h * 0.030, color: Self.colParchment, mono: false)
        drawMinimalChip(btnPrevChar, label: "◀", bg: Self.colSurfaceHi, fg: Self.colParchment, textSize: h * 0.032)
        drawMinimalChip(btnNextChar, label: "▶", bg: Self.colSurfaceHi, fg: Self.colParchment, textSize: h * 0.032)

        drawInstrumentCard(btnLanHost, title: "创建房间", sub: "房主 · \(selectedCat.name)", primary: true, accent: Self.colAmber, h: h)
        drawInstrumentCard(btnLanAutoJoin, title: "自动搜房", sub: "同 Wi-Fi 一键加入", primary: false, accent: Self.colCyan, h: h)
        drawInstrumentCard(btnLanIpJoin, title: "输入 IP 加入", sub: "热点直连房主", primary: false, accent: Self.colParchment, h: h)
    }

    func drawTrainingToolbar(h: CGFloat, btnDummyMode: CGRect, btnFullEnergy: CGRect, dummyModeLabel: String) {
        drawMinimalChip(btnDummyMode, label: "木桩: \(dummyModeLabel)", bg: Self.colSurface, fg: Self.colCyan, textSize: h * 0.025)
        drawMinimalChip(btnFullEnergy, label: "满能量", bg: Self.colSurface, fg: Self.colAmber, textSize: h * 0.025)
    }

    func drawVirtualJoystick(_ ctx: CGContext, base: CGPoint, radius: CGFloat, knob: CGPoint, active: Bool) {
        uiColor(0x6612151E).setFill()
        ctx.fillEllipse(in: CGRect(x: base.x - radius, y: base.y - radius, width: radius * 2, height: radius * 2))
        uiColor(active ? 0xAA38D9E8 : Self.colHairline).setStroke()
        ctx.setLineWidth(2.2)
        ctx.strokeEllipse(in: CGRect(x: base.x - radius, y: base.y - radius, width: radius * 2, height: radius * 2))

        let knobR = radius * 0.38
        uiColor(active ? Self.colAmber : Self.colSurfaceHi).setFill()
        ctx.fillEllipse(in: CGRect(x: knob.x - knobR, y: knob.y - knobR, width: knobR * 2, height: knobR * 2))
    }

    func drawAuraInstrument(_ ctx: CGContext, cat: CatFighter, x: CGFloat, y: CGFloat, w: CGFloat, barH: CGFloat,
                            leftAlign: Bool, isMeBar: Bool, isLan: Bool, h: CGFloat) {
        let prefix = isMeBar ? "我方 · " : (isLan ? "对手 · " : "敌方 · ")
        let nameStr = prefix + cat.name
        let hpStr = "\(Int(ceil(cat.aura)))"
        drawAlignedText(nameStr, x: leftAlign ? x : x + w, y: y + h * 0.012, size: h * 0.030,
                        color: isMeBar ? Self.colCyan : Self.colVermilion, alignRight: !leftAlign)
        drawAlignedText(hpStr, x: leftAlign ? x + w : x, y: y + h * 0.012, size: h * 0.025,
                        color: Self.colMutedText, alignRight: leftAlign)

        let by = y + h * 0.039
        let bgRect = CGRect(x: x, y: by, width: w, height: barH)
        uiColor(0x990D1017).setFill(); UIBezierPath(roundedRect: bgRect, cornerRadius: 4).fill()
        uiColor(Self.colHairline).setStroke()
        let border = UIBezierPath(roundedRect: bgRect, cornerRadius: 4); border.lineWidth = 1.2; border.stroke()

        let ratio = CGFloat(max(0, min(1, cat.aura / cat.maxAura)))
        uiColor(ratio > 0.30 ? (leftAlign ? Self.colAmber : Self.colParchment) : Self.colVermilion).setFill()
        let fillRect = leftAlign ? CGRect(x: x, y: by, width: w * ratio, height: barH)
                                 : CGRect(x: x + w * (1 - ratio), y: by, width: w * ratio, height: barH)
        UIBezierPath(roundedRect: fillRect, cornerRadius: 4).fill()

        let ey = by + barH + h * 0.010, eh = max(4, barH * 0.28)
        uiColor(0x660D1017).setFill(); ctx.fill(CGRect(x: x, y: ey, width: w, height: eh))
        let er = CGFloat(max(0, min(1, cat.codeEnergy / cat.maxCodeEnergy)))
        uiColor(er >= 1 ? Self.colAmber : Self.colCyan).setFill()
        ctx.fill(leftAlign ? CGRect(x: x, y: ey, width: w * er, height: eh)
                           : CGRect(x: x + w * (1 - er), y: ey, width: w * er, height: eh))
    }

    func drawComboReadout(combo: Int, totalDmg: Float, pad: CGFloat, h: CGFloat) {
        drawAlignedText("\(combo) HIT", x: pad * 1.1, y: h * 0.22,
                        size: h * (0.068 + min(0.024, CGFloat(combo) * 0.004)),
                        color: combo >= 5 ? Self.colVermilion : Self.colAmber, alignRight: false)
        let sub = (combo >= 4 ? "底层代码暴走" : "连段压制") + " · \(Int(round(totalDmg))) DMG"
        drawAlignedText(sub, x: pad * 1.1, y: h * 0.30, size: h * 0.026, color: Self.colMutedText, alignRight: false)
    }

    func drawTopLabel(_ label: String, w: CGFloat, pad: CGFloat, h: CGFloat) {
        drawCenteredText(label, cx: w * 0.5, y: pad + h * 0.022, size: h * 0.024, color: Self.colMutedText, mono: true)
    }

    func drawUltimateCutin(_ ctx: CGContext, w: CGFloat, h: CGFloat, progress: Float, caster: CatFighter, renderer: CatRenderer) {
        let enter = CGFloat(min(1, progress / 0.22))
        let exit = CGFloat(progress > 0.80 ? (1 - progress) / 0.20 : 1)
        let alpha = max(0, min(1, exit))
        let a220 = UInt32(alpha * 225) << 24

        uiColor(a220 | 0x00090B11).setFill()
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))

        let bandHalf = h * 0.23 * enter
        let cy = h * 0.50, skew = h * 0.10
        ctx.beginPath()
        ctx.move(to: CGPoint(x: 0, y: cy - bandHalf + skew))
        ctx.addLine(to: CGPoint(x: w, y: cy - bandHalf - skew))
        ctx.addLine(to: CGPoint(x: w, y: cy + bandHalf - skew))
        ctx.addLine(to: CGPoint(x: 0, y: cy + bandHalf + skew))
        ctx.closePath()
        uiColor((UInt32(alpha * 235) << 24) | 0x001D2232).setFill()
        ctx.fillPath()

        uiColor((UInt32(alpha * 255) << 24) | 0x00F5A623).setStroke()
        ctx.setLineWidth(h * 0.010)
        ctx.move(to: CGPoint(x: 0, y: cy - bandHalf + skew)); ctx.addLine(to: CGPoint(x: w, y: cy - bandHalf - skew))
        ctx.move(to: CGPoint(x: 0, y: cy + bandHalf + skew)); ctx.addLine(to: CGPoint(x: w, y: cy + bandHalf - skew))
        ctx.strokePath()

        let slideX = w * (0.28 * enter + (1 - enter) * -0.15)
        renderer.drawCatPortrait(ctx, cat: caster, cx: slideX, cy: cy + h * 0.02, u: h * 0.34)

        let ultTitle: String
        switch caster.breed {
        case .cowCat: ultTitle = "老吴掌谱 · 纱窗终结式"
        case .tabbyCat: ultTitle = "初代街霸 · 狂风乱爪"
        case .blackCat: ultTitle = "绿影刺杀 · 暗夜连斩"
        case .calicoCat: ultTitle = "菜场震怒 · 泰山压顶"
        case .maodieOrange: ultTitle = "圆头觉醒 · 终极老吴"
        case .cougarBoss: ultTitle = "护崽绝学 · 裂地咆哮"
        }
        let textX = w * (0.64 + (1 - enter) * 0.25)
        drawCenteredText("奥义 · 底层代码觉醒", cx: textX, y: cy - h * 0.08, size: h * 0.032,
                         color: (UInt32(alpha * 255) << 24) | 0x0038D9E8, mono: true)
        drawCenteredText(ultTitle, cx: textX, y: cy + h * 0.01, size: h * 0.072,
                         color: (UInt32(alpha * 255) << 24) | 0x00F5A623, mono: false)

        let barH = h * 0.11 * enter
        uiColor((UInt32(alpha * 255) << 24) | 0x0007090D).setFill()
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: barH))
        ctx.fill(CGRect(x: 0, y: h - barH, width: w, height: barH))
    }

    func drawUltFinishBanner(_ ctx: CGContext, w: CGFloat, h: CGFloat, timer: Float) {
        let alpha = min(1, timer / 0.25)
        let a = UInt32(alpha * 245) << 24
        let rect = CGRect(x: w * 0.22, y: h * 0.36, width: w * 0.56, height: h * 0.18)
        let path = UIBezierPath(roundedRect: rect, cornerRadius: h * 0.02)
        uiColor(a | 0x00111319).setFill(); path.fill()
        uiColor(a | 0x00F5A623).setStroke(); path.lineWidth = 4; path.stroke()
        drawCenteredText("奥义终结 · 一击破防", cx: w * 0.5, y: h * 0.45, size: h * 0.078, color: a | 0x00F5A623, mono: false)
    }

    func drawResultOverlay(_ ctx: CGContext, w: CGFloat, h: CGFloat, isDefeat: Bool, isStageClear: Bool,
                           headline: String, subline: String, btnPrimary: CGRect, btnSecondary: CGRect) {
        uiColor(0xD40D1017).setFill()
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        drawCenteredText(isDefeat ? "STANDOFF LOST" : "STANDOFF VICTORY", cx: w * 0.5, y: h * 0.28,
                         size: h * 0.028, color: isDefeat ? Self.colVermilion : Self.colAmber, mono: true)
        drawCenteredText(headline, cx: w * 0.5, y: h * 0.38, size: h * 0.088, color: Self.colParchment, mono: false)
        drawCenteredText(subline, cx: w * 0.5, y: h * 0.49, size: h * 0.036, color: Self.colMutedText, mono: false)
        drawInstrumentCard(btnPrimary, title: isStageClear ? "挑战下一关" : "再来一局", sub: "", primary: true, accent: Self.colAmber, h: h)
        drawInstrumentCard(btnSecondary, title: "返回主菜单", sub: "", primary: false, accent: Self.colParchment, h: h)
    }

    func drawMinimalChip(_ r: CGRect, label: String, bg: UInt32, fg: UInt32, textSize: CGFloat) {
        let path = UIBezierPath(roundedRect: r, cornerRadius: r.height * 0.28)
        uiColor(bg).setFill(); path.fill()
        uiColor(Self.colHairline).setStroke(); path.lineWidth = 1.5; path.stroke()
        drawCenteredText(label, cx: r.midX, y: r.midY, size: textSize, color: fg, mono: false)
    }

    func drawInstrumentCard(_ r: CGRect, title: String, sub: String, primary: Bool, accent: UInt32, h: CGFloat) {
        let path = UIBezierPath(roundedRect: r, cornerRadius: h * 0.020)
        uiColor(primary ? accent : Self.colSurface).setFill(); path.fill()
        uiColor(primary ? accent : ((accent & 0x00FFFFFF) | 0x66000000)).setStroke()
        path.lineWidth = primary ? 2 : 1.6; path.stroke()

        let fg: UInt32 = primary ? 0xFF111319 : Self.colParchment
        if sub.isEmpty {
            drawCenteredText(title, cx: r.midX, y: r.midY, size: h * 0.044, color: fg, mono: false)
        } else {
            drawCenteredText(title, cx: r.midX, y: r.midY - h * 0.018, size: h * 0.042, color: fg, mono: false)
            drawCenteredText(sub, cx: r.midX, y: r.midY + h * 0.022, size: h * 0.024, color: primary ? 0xBB111319 : Self.colMutedText, mono: false)
        }
    }

    func drawCircleKey(_ ctx: CGContext, r: CGRect, iconId: Int, label: String, accent: UInt32, cdRatio: Float, filled: Bool) {
        let cx = r.midX, cy = r.midY, rad = min(r.width, r.height) * 0.5
        let onCd = cdRatio > 0.01
        uiColor(filled && !onCd ? accent : (onCd ? 0xAA11141D : Self.colSurface)).setFill()
        ctx.fillEllipse(in: r)
        uiColor(onCd ? 0x26F4EFE6 : ((accent & 0x00FFFFFF) | (filled ? 0xFF000000 : 0xBB000000))).setStroke()
        ctx.setLineWidth(filled ? 2.8 : 2.2)
        ctx.strokeEllipse(in: r)

        if onCd {
            uiColor(accent).setStroke(); ctx.setLineWidth(3.4)
            let start = -CGFloat.pi * 0.5
            let end = start + CGFloat(1 - min(1, cdRatio)) * .pi * 2
            ctx.addArc(center: CGPoint(x: cx, y: cy), radius: rad, startAngle: start, endAngle: end, clockwise: false)
            ctx.strokePath()
        }

        let iconCol: UInt32 = filled && !onCd ? 0xFF111319 : (onCd ? 0x66F4EFE6 : Self.colParchment)
        drawSkillIcon(ctx, iconId: iconId, cx: cx, cy: cy - rad * 0.14, s: rad * 0.44, col: iconCol)
        let txtCol: UInt32 = filled && !onCd ? 0xCC111319 : (onCd ? 0x55F4EFE6 : ((accent & 0x00FFFFFF) | 0xEE000000))
        drawCenteredText(label, cx: cx, y: cy + rad * 0.52, size: rad * 0.34, color: txtCol, mono: false)
    }

    private func drawSkillIcon(_ ctx: CGContext, iconId: Int, cx: CGFloat, cy: CGFloat, s: CGFloat, col: UInt32) {
        uiColor(col).setFill()
        uiColor(col).setStroke()
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        switch iconId {
        case Self.iconClaw:
            ctx.fillEllipse(in: CGRect(x: cx - s * 0.34, y: cy + s * 0.18 - s * 0.34, width: s * 0.68, height: s * 0.68))
            ctx.fillEllipse(in: CGRect(x: cx - s * 0.55, y: cy - s * 0.37, width: s * 0.30, height: s * 0.30))
            ctx.fillEllipse(in: CGRect(x: cx - s * 0.16, y: cy - s * 0.56, width: s * 0.32, height: s * 0.32))
            ctx.fillEllipse(in: CGRect(x: cx + s * 0.25, y: cy - s * 0.37, width: s * 0.30, height: s * 0.30))
        case Self.iconLaoWu:
            ctx.fillEllipse(in: CGRect(x: cx - s * 0.62, y: cy - s * 0.16, width: s * 0.32, height: s * 0.32))
            ctx.setLineWidth(s * 0.18)
            ctx.addArc(center: CGPoint(x: cx - s * 0.18, y: cy), radius: s * 0.40, startAngle: -55 * .pi / 180, endAngle: 55 * .pi / 180, clockwise: false)
            ctx.strokePath()
            ctx.addArc(center: CGPoint(x: cx - s * 0.18, y: cy), radius: s * 0.68, startAngle: -50 * .pi / 180, endAngle: 50 * .pi / 180, clockwise: false)
            ctx.strokePath()
        case Self.iconSlam:
            ctx.setLineWidth(s * 0.20)
            ctx.move(to: CGPoint(x: cx, y: cy - s * 0.68)); ctx.addLine(to: CGPoint(x: cx, y: cy + s * 0.18))
            ctx.move(to: CGPoint(x: cx - s * 0.34, y: cy - s * 0.18)); ctx.addLine(to: CGPoint(x: cx, y: cy + s * 0.18))
            ctx.move(to: CGPoint(x: cx + s * 0.34, y: cy - s * 0.18)); ctx.addLine(to: CGPoint(x: cx, y: cy + s * 0.18))
            ctx.strokePath()
            ctx.strokeEllipse(in: CGRect(x: cx - s * 0.70, y: cy + s * 0.28, width: s * 1.40, height: s * 0.34))
        case Self.iconUlt:
            ctx.move(to: CGPoint(x: cx, y: cy - s * 0.82))
            ctx.addLine(to: CGPoint(x: cx + s * 0.24, y: cy - s * 0.24))
            ctx.addLine(to: CGPoint(x: cx + s * 0.82, y: cy))
            ctx.addLine(to: CGPoint(x: cx + s * 0.24, y: cy + s * 0.24))
            ctx.addLine(to: CGPoint(x: cx, y: cy + s * 0.82))
            ctx.addLine(to: CGPoint(x: cx - s * 0.24, y: cy + s * 0.24))
            ctx.addLine(to: CGPoint(x: cx - s * 0.82, y: cy))
            ctx.addLine(to: CGPoint(x: cx - s * 0.24, y: cy - s * 0.24))
            ctx.closePath(); ctx.fillPath()
        case Self.iconHeal:
            UIBezierPath(roundedRect: CGRect(x: cx - s * 0.22, y: cy - s * 0.68, width: s * 0.44, height: s * 1.36), cornerRadius: s * 0.10).fill()
            UIBezierPath(roundedRect: CGRect(x: cx - s * 0.68, y: cy - s * 0.22, width: s * 1.36, height: s * 0.44), cornerRadius: s * 0.10).fill()
        case Self.iconTruck:
            UIBezierPath(roundedRect: CGRect(x: cx - s * 0.82, y: cy - s * 0.48, width: s * 0.92, height: s * 0.74), cornerRadius: s * 0.10).fill()
            UIBezierPath(roundedRect: CGRect(x: cx + s * 0.18, y: cy - s * 0.30, width: s * 0.64, height: s * 0.56), cornerRadius: s * 0.12).fill()
            ctx.fillEllipse(in: CGRect(x: cx - s * 0.66, y: cy + s * 0.24, width: s * 0.40, height: s * 0.40))
            ctx.fillEllipse(in: CGRect(x: cx + s * 0.28, y: cy + s * 0.24, width: s * 0.40, height: s * 0.40))
        case Self.iconHiss:
            ctx.setLineWidth(s * 0.18)
            ctx.move(to: CGPoint(x: cx, y: cy - s * 0.72))
            ctx.addLine(to: CGPoint(x: cx + s * 0.62, y: cy - s * 0.38))
            ctx.addLine(to: CGPoint(x: cx + s * 0.50, y: cy + s * 0.30))
            ctx.addLine(to: CGPoint(x: cx, y: cy + s * 0.74))
            ctx.addLine(to: CGPoint(x: cx - s * 0.50, y: cy + s * 0.30))
            ctx.addLine(to: CGPoint(x: cx - s * 0.62, y: cy - s * 0.38))
            ctx.closePath(); ctx.strokePath()
        case Self.iconRoll:
            ctx.setLineWidth(s * 0.18)
            ctx.addArc(center: CGPoint(x: cx, y: cy), radius: s * 0.56, startAngle: -60 * .pi / 180, endAngle: 205 * .pi / 180, clockwise: false)
            ctx.strokePath()
        default: // iconJump
            ctx.setLineWidth(s * 0.20)
            ctx.move(to: CGPoint(x: cx - s * 0.48, y: cy - s * 0.04)); ctx.addLine(to: CGPoint(x: cx, y: cy - s * 0.54)); ctx.addLine(to: CGPoint(x: cx + s * 0.48, y: cy - s * 0.04))
            ctx.move(to: CGPoint(x: cx - s * 0.48, y: cy + s * 0.44)); ctx.addLine(to: CGPoint(x: cx, y: cy - s * 0.06)); ctx.addLine(to: CGPoint(x: cx + s * 0.48, y: cy + s * 0.44))
            ctx.strokePath()
        }
    }

    private func drawCenteredText(_ text: String, cx: CGFloat, y: CGFloat, size: CGFloat, color: UInt32, mono: Bool) {
        let font = mono ? UIFont.monospacedSystemFont(ofSize: size, weight: .bold) : UIFont.boldSystemFont(ofSize: size)
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: uiColor(color)]
        let sz = (text as NSString).size(withAttributes: attrs)
        (text as NSString).draw(at: CGPoint(x: cx - sz.width * 0.5, y: y - sz.height * 0.5), withAttributes: attrs)
    }

    private func drawAlignedText(_ text: String, x: CGFloat, y: CGFloat, size: CGFloat, color: UInt32, alignRight: Bool) {
        let font = UIFont.boldSystemFont(ofSize: size)
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: uiColor(color)]
        let sz = (text as NSString).size(withAttributes: attrs)
        (text as NSString).draw(at: CGPoint(x: alignRight ? x - sz.width : x, y: y), withAttributes: attrs)
    }

    private func uiColor(_ argb: UInt32) -> UIColor {
        UIColor(red: CGFloat((argb >> 16) & 0xFF) / 255,
                green: CGFloat((argb >> 8) & 0xFF) / 255,
                blue: CGFloat(argb & 0xFF) / 255,
                alpha: CGFloat((argb >> 24) & 0xFF) / 255)
    }
}
