import Foundation

protocol CatAiActions: AnyObject {
    func onFireLaoWu(_ ai: CatFighter)
    func onSlam(_ ai: CatFighter)
    func onHiss(_ ai: CatFighter)
    func onUltimate(_ ai: CatFighter)
    func onHeal(_ ai: CatFighter)
    func onDash()
}

final class CatAiController {
    enum DummyMode: Int, CaseIterable {
        case stand = 0
        case guardAuto = 1
        case parryTrain = 2

        var label: String {
            switch self {
            case .stand: return "木桩"
            case .guardAuto: return "自动哈气"
            case .parryTrain: return "弹反特训"
            }
        }
    }

    private var thinkTimer: Float = 0.55
    private var moveX: Float = 0
    private var moveY: Float = 0

    func reset() {
        thinkTimer = 0.50
        moveX = 0
        moveY = 0
    }

    func updateTrainingDummy(dt: Float, dummy: CatFighter, p1: CatFighter, mode: DummyMode, actions: CatAiActions) {
        if dummy.state == .idle && dummy.aura < dummy.maxAura {
            dummy.aura = min(dummy.maxAura, dummy.aura + dt * 24)
        }
        if mode == .guardAuto {
            if (p1.state == .melee1 || p1.state == .slamLeap) && abs(p1.x - dummy.x) < 0.25 && dummy.hissCooldown <= 0 {
                actions.onHiss(dummy)
            }
        } else if mode == .parryTrain {
            thinkTimer -= dt
            if thinkTimer <= 0 && abs(p1.x - dummy.x) < 0.25 {
                thinkTimer = 1.6
                if dummy.slamCooldown <= 0 { actions.onSlam(dummy) }
                else { dummy.triggerMelee() }
            }
        }
    }

    func updateArcadeAi(dt: Float, stageIndex: Int, w: Float, enemy: CatFighter, p1: CatFighter,
                        waves: [CatRenderer.SonicWave], enemyHealCd: Float, actions: CatAiActions) {
        if enemy.state == .retreat || p1.state == .retreat { return }

        let dx = p1.x - enemy.x
        let dy = p1.y - enemy.y
        let distX = abs(dx)
        let distY = abs(dy)
        let toP1X: Float = dx >= 0 ? 1 : -1
        let toP1Y: Float = abs(dy) > 0.08 ? (dy >= 0 ? 1 : -1) : 0

        if enemy.state == .laowuCharge {
            if enemy.chargeRatio >= min(0.95, 0.42 + Float(stageIndex) * 0.065) || distX < 0.18 {
                actions.onFireLaoWu(enemy)
            }
            return
        }

        enemy.setMoveInput(dirX: moveX, dirY: moveY)
        thinkTimer -= dt
        if thinkTimer > 0 { return }

        thinkTimer = max(0.18, 0.54 - Float(stageIndex) * 0.042) + Float.random(in: 0...0.18)

        for wave in waves where wave.fromLeft && abs(wave.laneY - enemy.y) < 0.20 && abs(wave.x - enemy.x * w) < w * 0.24 {
            moveX = 0
            moveY = enemy.y > 0.5 ? -1 : 1
            if Float.random(in: 0...1) < 0.45 {
                if enemy.triggerRoll(dirX: 0, dirY: moveY) { actions.onDash() }
            }
            return
        }

        if enemy.codeEnergy >= enemy.maxCodeEnergy && distX < 0.35 {
            actions.onUltimate(enemy)
            return
        }

        if (p1.state == .slamLeap || p1.state == .melee3) && distX < 0.26 && distY < 0.30 && enemy.hissCooldown <= 0
            && Float.random(in: 0...1) < min(0.68, 0.20 + Float(stageIndex) * 0.055) {
            actions.onHiss(enemy)
            return
        }

        if distY > 0.20 {
            moveX = distX > 0.25 ? toP1X * 0.7 : 0
            moveY = toP1Y
            return
        }

        if distX < 0.19 {
            moveX = 0; moveY = 0
            let r = Float.random(in: 0...1)
            if r < 0.52 { enemy.triggerMelee() }
            else if r < 0.78 && enemy.slamCooldown <= 0 { actions.onSlam(enemy) }
            else if enemy.triggerRoll(dirX: -toP1X, dirY: Bool.random() ? 0.6 : -0.6) { actions.onDash() }
        } else if distX < 0.36 {
            let r = Float.random(in: 0...1)
            if r < 0.38 && enemy.slamCooldown <= 0 { actions.onSlam(enemy) }
            else if r < 0.65 { moveX = toP1X; moveY = toP1Y }
            else if r < 0.85 { moveX = 0; moveY = 0; enemy.startChargeLaoWu() }
            else if enemy.isGrounded && Float.random(in: 0...1) < 0.4 { enemy.triggerJump(); moveX = toP1X }
        } else {
            let r = Float.random(in: 0...1)
            if enemy.aura < enemy.maxAura * 0.45 && enemyHealCd <= 0 && r < 0.22 {
                moveX = 0; moveY = 0; actions.onHeal(enemy)
            } else if r < 0.55 { moveX = toP1X; moveY = toP1Y }
            else if r < 0.82 { moveX = 0; moveY = 0; enemy.startChargeLaoWu() }
            else if enemy.triggerRoll(dirX: toP1X, dirY: toP1Y) { actions.onDash() }
        }
    }
}
