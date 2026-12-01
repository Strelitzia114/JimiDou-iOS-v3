import Foundation

/// 2.5D Belt-Scroller Fighter (6 Distinct Cat Breeds, 1:1 ordinal & physics parity with Android CatFighter.java)
final class CatFighter {
    enum Breed: Int, CaseIterable {
        case cowCat = 0       // 奶牛猫 · 纱窗战神
        case tabbyCat = 1     // 狸花猫 · 初代街霸
        case blackCat = 2     // 暗夜黑猫 · 绿影刺客
        case calicoCat = 3    // 三花大姐 · 菜场霸王
        case maodieOrange = 4 // 圆头耄耋 · 橘猫王
        case cougarBoss = 5   // 护崽美洲狮 · 撼地掌始祖
    }

    enum State: Int, CaseIterable {
        case idle = 0
        case walk = 1
        case roll = 2
        case jump = 3
        case melee1 = 4
        case melee2 = 5
        case melee3 = 6
        case airSlash = 7
        case laowuCharge = 8
        case laowuShout = 9
        case slamLeap = 10
        case slamImpact = 11
        case hissGuard = 12
        case hitstun = 13
        case ultimate = 14
        case retreat = 15
    }

    struct Afterimage {
        var x: Float
        var y: Float
        var z: Float
        var alpha: Float = 0.48
        var rollDeg: Float
        var facingRight: Bool
        var tint: UInt32
    }

    let breed: Breed
    let name: String
    let title: String
    let traitDesc: String
    let pitchMult: Float
    let scale: Float
    let moveSpeedX: Float
    let moveSpeedY: Float
    let meleeDmgMult: Float
    let rollCdMax: Float
    let slamAoeMult: Float
    let sonicScaleMult: Float
    let healMult: Float

    var x: Float = 0.27
    var y: Float = 0.52
    var z: Float = 0
    var vx: Float = 0
    var vy: Float = 0
    var vz: Float = 0
    var facingRight: Bool
    var airJumpsLeft: Int = 1

    var state: State = .idle
    var stateTimer: Float = 0
    var hitDealtThisState: Bool = false
    var comboStep: Int = 0

    var aura: Float = 500
    var maxAura: Float = 500
    var codeEnergy: Float = 20
    let maxCodeEnergy: Float = 100

    var chargeRatio: Float = 0
    var earFlatten: Float = 0.15
    var backArch: Float = 0
    var jawOpen: Float = 0
    var squashY: Float = 1
    var tiltDeg: Float = 0
    var rollDeg: Float = 0
    var hitFlash: Float = 0
    var invulnTimer: Float = 0
    var superArmorTimer: Float = 0
    var critBuffTimer: Float = 0
    var rageTriggered: Bool = false
    var tailPhase: Float = 0
    var breathPhase: Float = 0
    var walkPhase: Float = 0

    var rollCooldown: Float = 0
    var slamCooldown: Float = 0
    var hissCooldown: Float = 0
    var justGuardWindow: Bool = false
    var ultHitTicks: Int = 0

    var afterimages: [Afterimage] = []
    private var afterimageTimer: Float = 0

    init(breed: Breed, startLeft: Bool) {
        self.breed = breed
        self.facingRight = startLeft
        switch breed {
        case .cowCat:
            name = "奶牛猫"; title = "纱窗战神"
            traitDesc = "翻滚冷却-30% · 二段跳更敏捷"
            maxAura = 500; pitchMult = 1.03; scale = 1.0
            moveSpeedX = 0.46; moveSpeedY = 1.15
            meleeDmgMult = 1.0; rollCdMax = 0.42
            slamAoeMult = 1.0; sonicScaleMult = 1.0; healMult = 1.0
        case .tabbyCat:
            name = "狸花猫"; title = "初代街霸"
            traitDesc = "爪击连段伤害+15%"
            maxAura = 500; pitchMult = 0.98; scale = 1.0
            moveSpeedX = 0.42; moveSpeedY = 1.02
            meleeDmgMult = 1.15; rollCdMax = 0.60
            slamAoeMult = 1.0; sonicScaleMult = 1.0; healMult = 1.0
        case .blackCat:
            name = "暗夜黑猫"; title = "绿影刺客"
            traitDesc = "移速最快 · 翻滚后下次爪击暴击+50%"
            maxAura = 500; pitchMult = 1.08; scale = 0.98
            moveSpeedX = 0.49; moveSpeedY = 1.22
            meleeDmgMult = 1.0; rollCdMax = 0.55
            slamAoeMult = 1.0; sonicScaleMult = 1.0; healMult = 1.0
        case .calicoCat:
            name = "三花大姐"; title = "菜场霸王"
            traitDesc = "撼地掌自带霸体且范围+20%"
            maxAura = 500; pitchMult = 1.05; scale = 1.04
            moveSpeedX = 0.43; moveSpeedY = 1.06
            meleeDmgMult = 1.05; rollCdMax = 0.60
            slamAoeMult = 1.20; sonicScaleMult = 1.0; healMult = 1.0
        case .maodieOrange:
            name = "圆头耄耋"; title = "橘猫王"
            traitDesc = "老吴声波+25% · 绿十字回血+25%"
            maxAura = 500; pitchMult = 0.91; scale = 1.10
            moveSpeedX = 0.43; moveSpeedY = 1.05
            meleeDmgMult = 1.0; rollCdMax = 0.62
            slamAoeMult = 1.0; sonicScaleMult = 1.25; healMult = 1.25
        case .cougarBoss:
            name = "护崽美洲狮"; title = "撼地掌始祖"
            traitDesc = "半血触发护崽狂暴霸体 · 撼地重伤"
            maxAura = 500; pitchMult = 0.78; scale = 1.24
            moveSpeedX = 0.46; moveSpeedY = 1.10
            meleeDmgMult = 1.12; rollCdMax = 0.62
            slamAoeMult = 1.18; sonicScaleMult = 1.12; healMult = 1.0
        }
        reset(startLeft: startLeft)
    }

    func reset(startLeft: Bool) {
        x = startLeft ? 0.27 : 0.73
        y = 0.55
        z = 0
        vx = 0; vy = 0; vz = 0
        facingRight = startLeft
        airJumpsLeft = 1
        state = .idle
        stateTimer = 0
        hitDealtThisState = false
        comboStep = 0
        aura = maxAura
        codeEnergy = 20
        chargeRatio = 0
        earFlatten = 0.16
        backArch = 0
        jawOpen = 0
        squashY = 1
        tiltDeg = 0
        rollDeg = 0
        hitFlash = 0
        invulnTimer = 0
        superArmorTimer = 0
        critBuffTimer = 0
        rageTriggered = false
        rollCooldown = 0
        slamCooldown = 0
        hissCooldown = 0
        justGuardWindow = false
        ultHitTicks = 0
        afterimages.removeAll(keepingCapacity: true)
    }

    var isGrounded: Bool { z <= 0.001 }

    var canStartAction: Bool {
        state == .idle || state == .walk || state == .jump
    }

    func setMoveInput(dirX: Float, dirY: Float) {
        if state == .retreat || state == .hitstun || state == .roll { return }
        let mag = hypot(dirX, dirY)
        if state == .idle || state == .walk {
            if mag > 0.12 {
                vx = dirX * moveSpeedX
                vy = dirY * moveSpeedY
                if abs(dirX) > 0.18 { facingRight = dirX > 0 }
                state = .walk
            } else {
                vx = 0; vy = 0; state = .idle
            }
        } else if state == .jump || state == .airSlash {
            let airCtrl: Float = (breed == .cowCat) ? 0.96 : 0.88
            vx = dirX * moveSpeedX * airCtrl
            vy = dirY * moveSpeedY * 0.65
        } else if state == .laowuCharge {
            vy = dirY * moveSpeedY * 0.48
        }
    }

    @discardableResult
    func triggerJump() -> Bool {
        if state == .hitstun || state == .retreat || state == .ultimate || state == .roll { return false }
        if isGrounded {
            vz = (breed == .cowCat) ? 1.32 : 1.24
            z = 0.01; airJumpsLeft = 1
            state = .jump; stateTimer = 0; squashY = 1.18
            return true
        } else if airJumpsLeft > 0 && (state == .jump || state == .airSlash) {
            airJumpsLeft -= 1
            vz = (breed == .cowCat) ? 1.16 : 1.08
            state = .jump; stateTimer = 0; squashY = 1.16
            return true
        }
        return false
    }

    @discardableResult
    func triggerRoll(dirX: Float, dirY: Float) -> Bool {
        if rollCooldown > 0 { return false }
        if state == .hitstun || state == .retreat || state == .ultimate || state == .roll { return false }
        let mag = hypot(dirX, dirY)
        let rx: Float
        let ry: Float
        if mag > 0.15 { rx = dirX / mag; ry = dirY / mag }
        else { rx = facingRight ? 1 : -1; ry = 0 }
        if abs(rx) > 0.15 { facingRight = rx > 0 }
        vx = rx * 1.08; vy = ry * 2.15
        if !isGrounded { vz = max(vz, 0.22) }
        state = .roll; stateTimer = 0; rollDeg = 0
        invulnTimer = 0.34; rollCooldown = rollCdMax
        if breed == .blackCat { critBuffTimer = 1.8 }
        return true
    }

    @discardableResult
    func triggerMelee() -> Bool {
        if state == .hitstun || state == .retreat || state == .ultimate { return false }
        if !isGrounded {
            if state == .jump || state == .roll {
                state = .airSlash; stateTimer = 0; rollDeg = 0; hitDealtThisState = false
                vx = (facingRight ? 1 : -1) * 0.34; vy = 0
                return true
            }
            return false
        }
        if state == .melee1 && stateTimer > 0.11 {
            state = .melee2; stateTimer = 0; hitDealtThisState = false
            vx = (facingRight ? 1 : -1) * 0.28; vy = 0; comboStep = 2
            return true
        }
        if state == .melee2 && stateTimer > 0.13 {
            state = .melee3; stateTimer = 0; hitDealtThisState = false
            vx = (facingRight ? 1 : -1) * 0.44; vy = 0; vz = 0.52; z = 0.01; comboStep = 3
            return true
        }
        if canStartAction || state == .roll {
            state = .melee1; stateTimer = 0; rollDeg = 0; hitDealtThisState = false
            vx = (facingRight ? 1 : -1) * 0.22; vy = 0; comboStep = 1
            return true
        }
        return false
    }

    @discardableResult
    func startChargeLaoWu() -> Bool {
        if !canStartAction && state != .roll { return false }
        state = .laowuCharge; stateTimer = 0; rollDeg = 0
        chargeRatio = 0.16; vx *= 0.2; vy = 0
        return true
    }

    func releaseLaoWu() -> Float {
        if state != .laowuCharge { return -1 }
        let power = max(0.2, min(1.0, chargeRatio))
        state = .laowuShout; stateTimer = 0; chargeRatio = 0
        vx = (facingRight ? -1 : 1) * (0.14 + 0.16 * power)
        codeEnergy = min(maxCodeEnergy, codeEnergy + 8 + 14 * power)
        return power
    }

    @discardableResult
    func triggerSlam() -> Bool {
        if slamCooldown > 0 { return false }
        if !canStartAction && state != .roll && state != .melee1 && state != .melee2 && state != .melee3 { return false }
        state = .slamLeap; stateTimer = 0; rollDeg = 0; hitDealtThisState = false
        slamCooldown = 1.05
        if breed == .calicoCat { superArmorTimer = max(superArmorTimer, 0.55) }
        let dir: Float = facingRight ? 1 : -1
        vy = 0
        if isGrounded { vx = dir * 0.70; vz = 0.78; z = 0.02 }
        else { vx = dir * 0.62; vz = -1.35 }
        codeEnergy = min(maxCodeEnergy, codeEnergy + 10)
        return true
    }

    func triggerHiss() -> Int {
        if hissCooldown > 0 { return 0 }
        if state == .retreat || state == .ultimate { return 0 }
        if state == .hitstun {
            if codeEnergy < 35 { return 0 }
            codeEnergy -= 35
            state = .hissGuard; stateTimer = 0; rollDeg = 0
            justGuardWindow = true; invulnTimer = 0.34; hissCooldown = 1.15
            vx = (facingRight ? -1 : 1) * 0.55; vy = 0
            return 2
        }
        state = .hissGuard; stateTimer = 0; rollDeg = 0
        justGuardWindow = true; hissCooldown = 0.85
        vx *= 0.2; vy = 0
        return 1
    }

    func triggerUltimate() -> Bool {
        if codeEnergy < maxCodeEnergy || state == .retreat || state == .hitstun { return false }
        codeEnergy = 0; state = .ultimate; stateTimer = 0; rollDeg = 0
        ultHitTicks = 0; invulnTimer = 0.85
        return true
    }

    @discardableResult
    func takeHit(dmg: Float, knockVx: Float, knockVz: Float, heavy: Bool) -> Bool {
        if state == .retreat { return false }
        var triggeredBossRage = false
        if superArmorTimer > 0 {
            aura = max(0, aura - dmg * 0.55)
            hitFlash = 0.7
            if aura <= 0 {
                state = .retreat; stateTimer = 0
                vx = (facingRight ? -1 : 1) * 0.85; vz = 0.45
            }
            return false
        }
        aura = max(0, aura - dmg)
        hitFlash = 1.0; rollDeg = 0
        vx = knockVx; vy = 0
        if knockVz > 0 { vz = knockVz; z = max(z, 0.01) }
        if aura <= 0 {
            state = .retreat; stateTimer = 0
            vx = (facingRight ? -1 : 1) * 0.85; vz = 0.45
        } else {
            if breed == .cougarBoss && !rageTriggered && aura <= maxAura * 0.5 {
                rageTriggered = true
                superArmorTimer = 3.5
                triggeredBossRage = true
            }
            state = .hitstun
            stateTimer = heavy ? -0.14 : 0
            chargeRatio = 0
        }
        return triggeredBossRage
    }

    func update(dt: Float, opponentX: Float, opponentY: Float) {
        stateTimer += dt
        breathPhase += dt * 3.8
        tailPhase += dt * (state == .hissGuard || state == .laowuCharge ? 12 : 4.2)
        if rollCooldown > 0 { rollCooldown = max(0, rollCooldown - dt) }
        if slamCooldown > 0 { slamCooldown = max(0, slamCooldown - dt) }
        if hissCooldown > 0 { hissCooldown = max(0, hissCooldown - dt) }
        if hitFlash > 0 { hitFlash = max(0, hitFlash - dt * 5.0) }
        if invulnTimer > 0 { invulnTimer = max(0, invulnTimer - dt) }
        if superArmorTimer > 0 { superArmorTimer = max(0, superArmorTimer - dt) }
        if critBuffTimer > 0 { critBuffTimer = max(0, critBuffTimer - dt) }

        for i in stride(from: afterimages.count - 1, through: 0, by: -1) {
            afterimages[i].alpha -= dt * 3.8
            if afterimages[i].alpha <= 0 { afterimages.remove(at: i) }
        }
        if state == .roll || state == .slamLeap || state == .ultimate || state == .melee3
            || (breed == .blackCat && critBuffTimer > 0 && state == .walk) {
            afterimageTimer -= dt
            if afterimageTimer <= 0 && afterimages.count < 8 {
                afterimageTimer = 0.040
                let tint: UInt32 = state == .ultimate ? 0xFFF5A623 : (state == .slamLeap ? 0xFFE84855 : (breed == .blackCat ? 0xFF52F278 : 0xFF38D9E8))
                afterimages.append(Afterimage(x: x, y: y, z: z, rollDeg: rollDeg, facingRight: facingRight, tint: tint))
            }
        }

        if (state == .idle || state == .hissGuard || state == .laowuCharge) && abs(opponentX - x) > 0.02 {
            facingRight = opponentX > x
        }

        let gravity: Float = 3.25
        x += vx * dt
        y += vy * dt
        if y < 0 { y = 0 } else if y > 1 { y = 1 }

        if !isGrounded || vz > 0 {
            z += vz * dt
            vz -= gravity * dt
            if z <= 0 {
                z = 0; vz = 0; airJumpsLeft = 1
                if state == .jump || state == .airSlash {
                    state = .idle; stateTimer = 0; squashY = 0.85
                } else if state == .slamLeap {
                    state = .slamImpact; stateTimer = 0; vx = 0; vy = 0; squashY = 0.72
                }
            }
        }

        if isGrounded && state != .walk && state != .roll && state != .ultimate && state != .laowuCharge {
            let damp = powf(0.002, dt)
            vx *= damp; vy *= damp
        }

        if state != .retreat {
            if x < 0.08 {
                x = 0.08
                if state == .hitstun && vx < -0.55 { vx = -vx * 0.55; vz = max(vz, 0.35) }
                else { vx = max(0, vx) }
            } else if x > 0.92 {
                x = 0.92
                if state == .hitstun && vx > 0.55 { vx = -vx * 0.55; vz = max(vz, 0.35) }
                else { vx = min(0, vx) }
            }
        }

        var tEar: Float = 0.14, tArch: Float = 0, tJaw: Float = 0, tSquash: Float = 1, tTilt: Float = 0
        switch state {
        case .idle: tSquash = 1 + 0.02 * sin(breathPhase)
        case .walk:
            walkPhase += dt * 16
            tSquash = 1 + 0.045 * abs(sin(walkPhase))
            tTilt = (vx * (facingRight ? 1 : -1)) > 0 ? 5 : -4
        case .roll:
            rollDeg = min(360, (stateTimer / 0.30) * 360)
            tEar = 0.95; tSquash = 0.85
            if stateTimer >= 0.30 {
                rollDeg = 0; state = isGrounded ? .idle : .jump
                stateTimer = 0; vx *= 0.3; vy *= 0.3
            }
        case .jump: tEar = 0.35; tSquash = vz > 0 ? 1.10 : 0.94; tTilt = vz > 0 ? -12 : 12
        case .melee1: tEar = 0.78; tArch = 0.25; tJaw = 0.50; tTilt = 10; if stateTimer >= 0.24 { state = .idle; stateTimer = 0 }
        case .melee2: tEar = 0.88; tArch = 0.45; tJaw = 0.75; tTilt = 14; if stateTimer >= 0.26 { state = .idle; stateTimer = 0 }
        case .melee3: tEar = 1.0; tArch = 0.65; tJaw = 1.0; tTilt = -16; tSquash = 1.14; if stateTimer >= 0.36 && isGrounded { state = .idle; stateTimer = 0 }
        case .airSlash: tEar = 0.95; tJaw = 0.85; tTilt = 20; if stateTimer >= 0.28 { state = .jump; stateTimer = 0 }
        case .laowuCharge:
            chargeRatio = min(1, chargeRatio + dt * 1.05)
            tEar = 0.55 + 0.45 * chargeRatio; tArch = 0.35 + 0.45 * chargeRatio
            tJaw = 0.3 + 0.35 * chargeRatio; tSquash = 1 - 0.08 * chargeRatio; tTilt = -6 * chargeRatio
        case .laowuShout: tEar = 1.0; tArch = 0.55; tJaw = 1.0; tSquash = 1.08; tTilt = 6; if stateTimer >= 0.34 { state = .idle; stateTimer = 0 }
        case .slamLeap: tEar = 1.0; tArch = 0.65; tJaw = 0.95; tTilt = vz > 0 ? -14 : 24; if stateTimer > 0.14 && vz > -0.8 { vz -= 3.8 * dt }
        case .slamImpact: tEar = 1.0; tArch = 0.25; tJaw = 1.0; tSquash = 0.76; tTilt = 14; if stateTimer >= 0.28 { state = .idle; stateTimer = 0 }
        case .hissGuard:
            tEar = 1.0; tArch = 1.0; tJaw = 0.95; tSquash = 1.04; tTilt = 0
            justGuardWindow = stateTimer < 0.28
            if stateTimer >= 0.52 { justGuardWindow = false; state = .idle; stateTimer = 0 }
        case .hitstun: tEar = 1.0; tArch = 0.70; tJaw = 0.7; tTilt = -20; tSquash = 0.88; if stateTimer >= 0.26 && isGrounded { state = .idle; stateTimer = 0 }
        case .ultimate:
            tEar = 1.0; tArch = 0.95; tJaw = 1.0; tTilt = 14
            vx = (facingRight ? 1 : -1) * (abs(opponentX - x) > 0.13 ? 0.95 : 0.15)
            vy = (opponentY - y) * 3.5
            if stateTimer >= 0.92 { state = .idle; stateTimer = 0; vx = 0; vy = 0 }
        case .retreat: tEar = 1.0; tArch = 0.85; tTilt = -24; tSquash = 0.85
        }

        if state != .roll { rollDeg = 0 }
        let lerp = min(1, dt * 18)
        earFlatten += (tEar - earFlatten) * lerp
        backArch += (tArch - backArch) * lerp
        jawOpen += (tJaw - jawOpen) * lerp
        squashY += (tSquash - squashY) * lerp
        tiltDeg += (tTilt - tiltDeg) * lerp
    }
}
