import UIKit

/// iOS High-FPS 2.5D GameView (CADisplayLink + CoreGraphics + Android/iOS Cross-Play LAN)
final class GameView: UIView, LanMatchDelegate, CatAiActions {
    enum Screen { case title, lanLobby, playing, stageClear, victory, defeat }
    enum Mode { case arcade1P, training, lanHost, lanGuest }

    private static let stageNames = [
        "1/9 · 便利店门口",
        "2/9 · 公园湖畔小道",
        "3/9 · 老街灯笼巷口",
        "4/9 · 夕阳小区广场",
        "5/9 · 夜市巷口遭遇",
        "6/9 · 午夜林荫突袭",
        "7/9 · 菜场深巷霸主",
        "8/9 · 晚霞天台决战",
        "9/9 BOSS · 犹他红岩山路"
    ]

    private static let stageEnemies: [CatFighter.Breed] = [
        .tabbyCat, .blackCat, .calicoCat, .cowCat, .maodieOrange,
        .blackCat, .calicoCat, .maodieOrange, .cougarBoss
    ]

    weak var hostViewController: UIViewController?

    private var displayLink: CADisplayLink?
    private var lastTs: CFTimeInterval = 0
    private var fpsCounter = 0
    private var fpsAccum: Float = 0
    private var currentFps = 60

    private let audio = LaoWuAudioEngine()
    private lazy var lan = LanMatchManager(delegate: self)
    private let renderer = CatRenderer()
    private let hud = HudRenderer()
    private let aiController = CatAiController()

    private let pktLock = NSLock()
    private var incomingPackets: [String] = []

    private var screen: Screen = .title
    private var mode: Mode = .arcade1P
    private var stageIndex = 0
    private var selectedBreedIdx = 0
    private var previewCat: CatFighter
    private var dummyMode: CatAiController.DummyMode = .stand

    private var p1: CatFighter
    private var enemy: CatFighter

    private var waves: [CatRenderer.SonicWave] = []
    private var shocks: [CatRenderer.Shockwave] = []
    private var slashes: [CatRenderer.SlashEffect] = []
    private var sparks: [CatRenderer.HitSpark] = []
    private var cracks: [CatRenderer.GroundCrack] = []
    private var bubbles: [CatRenderer.FloatingBubble] = []
    private var trucks: [CatRenderer.DayunTruck] = []

    private var p1SummonCd: Float = 0, enemySummonCd: Float = 0
    private var p1HealCd: Float = 0, enemyHealCd: Float = 0
    private var p1HealHot: Float = 0, enemyHealHot: Float = 0

    private var shakeTimer: Float = 0, shakeIntensity: Float = 0
    private var hitStopTimer: Float = 0
    private var slowMoTimer: Float = 0
    private var ultCutinTimer: Float = 0
    private var ultFinishBannerTimer: Float = 0
    private var ultCutinCaster: CatFighter?
    private var zoomPunch: Float = 0
    private var superDim: Float = 0
    private var lanSyncTimer: Float = 0

    private var p1Combo = 0
    private var p1ComboDmg: Float = 0
    private var p1ComboTimer: Float = 0
    private var lanP1Wins = 0
    private var lanP2Wins = 0
    private var resultHeadline = ""
    private var resultSubline = ""
    private var lanStatusText = "同一 Wi-Fi 或手机热点即可与安卓/iOS好友联机"
    private var remoteMoveX: Float = 0, remoteMoveY: Float = 0

    // UI Hitboxes
    private var btnArcade = CGRect.zero, btnLan = CGRect.zero, btnTraining = CGRect.zero
    private var btnMute = CGRect.zero, btnBack = CGRect.zero
    private var btnActionPrimary = CGRect.zero, btnActionSecondary = CGRect.zero
    private var btnPrevChar = CGRect.zero, btnNextChar = CGRect.zero
    private var btnPrevCharLobby = CGRect.zero, btnNextCharLobby = CGRect.zero
    private var btnDummyMode = CGRect.zero, btnFullEnergy = CGRect.zero
    private var btnLanHost = CGRect.zero, btnLanAutoJoin = CGRect.zero, btnLanIpJoin = CGRect.zero

    // Joystick & Multi-touch
    private var joyBase = CGPoint.zero
    private var joyKnob = CGPoint.zero
    private var joyRadius: CGFloat = 60
    private var joyTouch: UITouch?
    private var moveInputX: Float = 0, moveInputY: Float = 0
    private var lastSentMoveX: Float = 0, lastSentMoveY: Float = 0

    private var btnRoll = CGRect.zero, btnClaw = CGRect.zero, btnJump = CGRect.zero
    private var btnLaoWu = CGRect.zero, btnSlam = CGRect.zero, btnHiss = CGRect.zero
    private var btnChew = CGRect.zero, btnUlt = CGRect.zero, btnSummon = CGRect.zero
    private var activeTouches: [ObjectIdentifier: String] = [:]

    private let impactLight = UIImpactFeedbackGenerator(style: .light)
    private let impactHeavy = UIImpactFeedbackGenerator(style: .heavy)

    override init(frame: CGRect) {
        let firstBreed = CatFighter.Breed.allCases[0]
        self.previewCat = CatFighter(breed: firstBreed, startLeft: true)
        self.p1 = CatFighter(breed: firstBreed, startLeft: true)
        self.enemy = CatFighter(breed: .tabbyCat, startLeft: false)
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        backgroundColor = UIColor(red: 0.067, green: 0.075, blue: 0.098, alpha: 1)
        startLoop()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func startLoop() {
        displayLink?.invalidate()
        let link = CADisplayLink(target: self, selector: #selector(onTick(_:)))
        if #available(iOS 15.0, *) {
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        }
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    func onHostPause() { displayLink?.isPaused = true; audio.onPause() }
    func onHostResume() { displayLink?.isPaused = false; lastTs = 0; audio.onResume() }

    @objc private func onTick(_ link: CADisplayLink) {
        if lastTs == 0 { lastTs = link.timestamp; return }
        let dt = Float(min(0.045, link.timestamp - lastTs))
        lastTs = link.timestamp
        fpsCounter += 1; fpsAccum += dt
        if fpsAccum >= 0.5 {
            currentFps = Int(round(Float(fpsCounter) / fpsAccum))
            fpsCounter = 0; fpsAccum = 0
        }
        updateGame(dt: dt)
        setNeedsDisplay()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        updateLayoutRects(w: bounds.width, h: bounds.height)
    }

    private func updateLayoutRects(w: CGFloat, h: CGFloat) {
        guard w > 0 && h > 0 else { return }
        let ref = min(h, w * 0.54)
        let pad = h * 0.042, topH = h * 0.085
        btnBack = CGRect(x: pad, y: pad, width: h * 0.145, height: topH)
        btnMute = CGRect(x: w - pad - h * 0.135, y: pad, width: h * 0.135, height: topH)

        let trainW = h * 0.22
        btnDummyMode = CGRect(x: w * 0.5 - trainW - pad * 0.4, y: pad + h * 0.055, width: trainW, height: topH * 0.85)
        btnFullEnergy = CGRect(x: w * 0.5 + pad * 0.4, y: pad + h * 0.055, width: trainW, height: topH * 0.85)

        let dockW = w * 0.23, dockH = h * 0.138, dockGap = w * 0.022, dockY = h * 0.775
        let startX = w * 0.5 - (dockW * 3 + dockGap * 2) * 0.5
        btnArcade = CGRect(x: startX, y: dockY, width: dockW, height: dockH)
        btnLan = CGRect(x: startX + dockW + dockGap, y: dockY, width: dockW, height: dockH)
        btnTraining = CGRect(x: startX + (dockW + dockGap) * 2, y: dockY, width: dockW, height: dockH)

        let pillW = min(w * 0.44, h * 0.85), arrowW = h * 0.09, arrowH = h * 0.095
        btnPrevChar = CGRect(x: w * 0.5 - pillW * 0.5 - arrowW - pad * 0.35, y: h * 0.57, width: arrowW, height: arrowH)
        btnNextChar = CGRect(x: w * 0.5 + pillW * 0.5 + pad * 0.35, y: h * 0.57, width: arrowW, height: arrowH)

        let lY = h * 0.58
        btnLanHost = CGRect(x: startX, y: lY, width: dockW, height: dockH)
        btnLanAutoJoin = CGRect(x: startX + dockW + dockGap, y: lY, width: dockW, height: dockH)
        btnLanIpJoin = CGRect(x: startX + (dockW + dockGap) * 2, y: lY, width: dockW, height: dockH)
        btnPrevCharLobby = CGRect(x: w * 0.16, y: h * 0.44, width: arrowW, height: arrowH * 0.85)
        btnNextCharLobby = CGRect(x: w * 0.84 - arrowW, y: h * 0.44, width: arrowW, height: arrowH * 0.85)

        btnActionPrimary = CGRect(x: w * 0.5 - dockW - pad * 0.5, y: h * 0.64, width: dockW, height: dockH)
        btnActionSecondary = CGRect(x: w * 0.5 + pad * 0.5, y: h * 0.64, width: dockW, height: dockH)

        joyRadius = ref * 0.145
        joyBase = CGPoint(x: pad + joyRadius * 1.15, y: h - pad - joyRadius * 1.05)
        if joyTouch == nil { joyKnob = joyBase }

        let rMain = ref * 0.102
        let cx0 = w - pad - rMain, cy0 = h - pad * 0.85 - rMain
        btnClaw = CGRect(x: cx0 - rMain, y: cy0 - rMain, width: rMain * 2, height: rMain * 2)

        let dist1 = ref * 0.255, r1 = ref * 0.066
        btnLaoWu = circleRect(cx0: cx0, cy0: cy0, dist: dist1, deg: 180, r: r1)
        btnSlam  = circleRect(cx0: cx0, cy0: cy0, dist: dist1, deg: 135, r: r1)
        btnUlt   = circleRect(cx0: cx0, cy0: cy0, dist: dist1, deg: 90, r: r1)

        let dist2 = ref * 0.435, r2 = ref * 0.056
        btnChew   = circleRect(cx0: cx0, cy0: cy0, dist: dist2, deg: 179, r: r2)
        btnSummon = circleRect(cx0: cx0, cy0: cy0, dist: dist2, deg: 162, r: r2)
        btnHiss   = circleRect(cx0: cx0, cy0: cy0, dist: dist2, deg: 140, r: r2)
        btnRoll   = circleRect(cx0: cx0, cy0: cy0, dist: dist2, deg: 118, r: r2)
        btnJump   = circleRect(cx0: cx0, cy0: cy0, dist: dist2, deg: 96, r: r2)
    }

    private func circleRect(cx0: CGFloat, cy0: CGFloat, dist: CGFloat, deg: CGFloat, r: CGFloat) -> CGRect {
        let rad = deg * .pi / 180
        let cx = cx0 + cos(rad) * dist
        let cy = cy0 - sin(rad) * dist
        return CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)
    }

    private func cycleBreed(_ delta: Int) {
        let all = CatFighter.Breed.allCases
        selectedBreedIdx = (selectedBreedIdx + delta + all.count) % all.count
        let b = all[selectedBreedIdx]
        previewCat = CatFighter(breed: b, startLeft: true)
        if screen == .title { p1 = CatFighter(breed: b, startLeft: true) }
        audio.playLaoWu(pitchMult: previewCat.pitchMult, power: 0.3)
    }

    private func setupMatch(stage: Int, gameMode: Mode) {
        stageIndex = stage
        mode = gameMode
        let selected = CatFighter.Breed.allCases[selectedBreedIdx]
        let p1Breed: CatFighter.Breed = (gameMode == .lanGuest) ? .cowCat : selected
        let enemyBreed: CatFighter.Breed = (gameMode == .lanHost) ? .maodieOrange
            : (gameMode == .lanGuest ? selected : Self.stageEnemies[max(0, min(Self.stageEnemies.count - 1, stage))])
        p1 = CatFighter(breed: p1Breed, startLeft: true)
        enemy = CatFighter(breed: enemyBreed, startLeft: false)
        clearEffectsAndTimers()
    }

    private func setupLanRoster(p1Breed: CatFighter.Breed, enemyBreed: CatFighter.Breed) {
        p1 = CatFighter(breed: p1Breed, startLeft: true)
        enemy = CatFighter(breed: enemyBreed, startLeft: false)
        clearEffectsAndTimers()
    }

    private func clearEffectsAndTimers() {
        waves.removeAll(); shocks.removeAll(); slashes.removeAll(); sparks.removeAll()
        cracks.removeAll(); bubbles.removeAll(); trucks.removeAll()
        p1SummonCd = 0; enemySummonCd = 0; p1HealCd = 0; enemyHealCd = 0; p1HealHot = 0; enemyHealHot = 0
        activeTouches.removeAll(); joyTouch = nil; moveInputX = 0; moveInputY = 0
        remoteMoveX = 0; remoteMoveY = 0; joyKnob = joyBase
        aiController.reset()
        p1Combo = 0; p1ComboDmg = 0; p1ComboTimer = 0
        shakeTimer = 0; hitStopTimer = 0; slowMoTimer = 0; ultCutinTimer = 0; ultFinishBannerTimer = 0; ultCutinCaster = nil
        zoomPunch = 0; superDim = 0
    }

    private func updateGame(dt rawDt: Float) {
        let w = Float(bounds.width), h = Float(bounds.height)
        guard w > 0 && h > 0 else { return }
        let u = h * 0.160

        processIncomingPackets(w: w, h: h, u: u)
        audio.setBattleBgmActive(screen == .playing)

        var dt = rawDt
        if shakeTimer > 0 { shakeTimer = max(0, shakeTimer - dt) }
        zoomPunch *= powf(0.004, dt)
        superDim *= powf(0.08, dt)
        if ultFinishBannerTimer > 0 { ultFinishBannerTimer = max(0, ultFinishBannerTimer - dt) }

        if ultCutinTimer > 0 { ultCutinTimer = max(0, ultCutinTimer - dt); return }
        if hitStopTimer > 0 { hitStopTimer = max(0, hitStopTimer - dt); return }
        if slowMoTimer > 0 { slowMoTimer = max(0, slowMoTimer - dt); dt *= 0.30 }

        if screen != .playing {
            p1.update(dt: dt, opponentX: enemy.x, opponentY: enemy.y)
            enemy.update(dt: dt, opponentX: p1.x, opponentY: p1.y)
            updateEffects(dt: dt, w: w, h: h, u: u, checkWaveHit: false)
            return
        }

        if p1SummonCd > 0 { p1SummonCd = max(0, p1SummonCd - dt) }
        if enemySummonCd > 0 { enemySummonCd = max(0, enemySummonCd - dt) }
        if p1HealCd > 0 { p1HealCd = max(0, p1HealCd - dt) }
        if enemyHealCd > 0 { enemyHealCd = max(0, enemyHealCd - dt) }
        if p1HealHot > 0 && p1.state != .retreat {
            p1HealHot = max(0, p1HealHot - dt)
            p1.aura = min(p1.maxAura, p1.aura + dt * 16 * p1.healMult)
        }
        if enemyHealHot > 0 && enemy.state != .retreat {
            enemyHealHot = max(0, enemyHealHot - dt)
            enemy.aura = min(enemy.maxAura, enemy.aura + dt * 16 * enemy.healMult)
        }
        if p1ComboTimer > 0 {
            p1ComboTimer -= dt
            if p1ComboTimer <= 0 { p1Combo = 0; p1ComboDmg = 0 }
        }

        if mode == .lanGuest {
            lanSyncTimer += dt
            if lanSyncTimer >= 0.040 || abs(moveInputX - lastSentMoveX) > 0.05 || abs(moveInputY - lastSentMoveY) > 0.05 {
                lanSyncTimer = 0
                lastSentMoveX = moveInputX; lastSentMoveY = moveInputY
                lan.send(String(format: "MV:%.2f,%.2f", moveInputX, moveInputY))
            }
            p1.update(dt: dt, opponentX: enemy.x, opponentY: enemy.y)
            enemy.update(dt: dt, opponentX: p1.x, opponentY: p1.y)
            updateEffects(dt: dt, w: w, h: h, u: u, checkWaveHit: false)
            return
        }

        p1.setMoveInput(dirX: moveInputX, dirY: moveInputY)
        p1.update(dt: dt, opponentX: enemy.x, opponentY: enemy.y)

        if mode == .arcade1P {
            aiController.updateArcadeAi(dt: dt, stageIndex: stageIndex, w: w, enemy: enemy, p1: p1, waves: waves, enemyHealCd: enemyHealCd, actions: self)
        } else if mode == .lanHost {
            enemy.setMoveInput(dirX: remoteMoveX, dirY: remoteMoveY)
        } else {
            aiController.updateTrainingDummy(dt: dt, dummy: enemy, p1: p1, mode: dummyMode, actions: self)
        }
        enemy.update(dt: dt, opponentX: p1.x, opponentY: p1.y)

        if p1.isGrounded && enemy.isGrounded && p1.state != .roll && enemy.state != .roll && p1.state != .ultimate && enemy.state != .ultimate {
            let dx = enemy.x - p1.x
            let dy = abs(enemy.y - p1.y)
            if abs(dx) < 0.095 && dy < 0.16 {
                let push = (0.095 - abs(dx)) * 0.5
                let sgn: Float = dx >= 0 ? 1 : -1
                p1.x = max(0.08, p1.x - sgn * push)
                enemy.x = min(0.92, enemy.x + sgn * push)
            }
        }

        resolveFighterAttacks(atk: p1, def: enemy, isP1Attacker: true, w: w, h: h, u: u)
        resolveFighterAttacks(atk: enemy, def: p1, isP1Attacker: false, w: w, h: h, u: u)
        updateEffects(dt: dt, w: w, h: h, u: u, checkWaveHit: true)

        if mode == .lanHost && lan.isConnected {
            lanSyncTimer += dt
            if lanSyncTimer >= 0.032 { lanSyncTimer = 0; sendLanSnapshot() }
        }

        if mode == .arcade1P || mode == .lanHost {
            if enemy.state == .retreat && enemy.stateTimer > 0.65 {
                if mode == .lanHost {
                    lanP1Wins += 1
                    screen = .victory
                    resultHeadline = "房主\(p1.name) · 获胜（\(lanP1Wins) : \(lanP2Wins)）"
                    resultSubline = "好友的\(enemy.name)破防撤退了"
                    lan.send("END:P1:\(lanP1Wins),\(lanP2Wins)")
                } else if stageIndex < Self.stageEnemies.count - 1 {
                    screen = .stageClear
                    resultHeadline = "气势碾压 · 对面破防"
                    resultSubline = "\(enemy.name)连滚带爬撤退，准备迎战下一位霸主"
                } else {
                    screen = .victory
                    resultHeadline = "全宇宙最幽默生物登顶"
                    resultSubline = "你用《老吴掌谱》击退了护崽美洲狮"
                }
            } else if p1.state == .retreat && p1.stateTimer > 0.65 {
                if mode == .lanHost {
                    lanP2Wins += 1
                    screen = .defeat
                    resultHeadline = "好友\(enemy.name) · 获胜（\(lanP1Wins) : \(lanP2Wins)）"
                    resultSubline = "\(p1.name)缩回屋里：“这波底层代码卡了”"
                    lan.send("END:P2:\(lanP1Wins),\(lanP2Wins)")
                } else {
                    screen = .defeat
                    resultHeadline = "气势破防 · 战术撤退"
                    resultSubline = "善用 Y 轴错位躲「老吴」声波，或受击时点「替身」脱身"
                }
            }
        }
    }

    private func sendLanSnapshot() {
        let s = String(format: "ST:%.3f,%.3f,%.3f,%d,%d,%.3f,%.1f,%.1f,%.2f,%.1f,%.2f,%.2f,%.2f|%.3f,%.3f,%.3f,%d,%d,%.3f,%.1f,%.1f,%.2f,%.1f,%.2f,%.2f,%.2f|%.2f,%.2f,%.2f,%.2f,%.2f,%.2f",
                       p1.x, p1.y, p1.z, p1.facingRight ? 1 : 0, p1.state.rawValue, p1.stateTimer, p1.aura, p1.codeEnergy, p1.chargeRatio, p1.superArmorTimer, p1.rollCooldown, p1.slamCooldown, p1.hissCooldown,
                       enemy.x, enemy.y, enemy.z, enemy.facingRight ? 1 : 0, enemy.state.rawValue, enemy.stateTimer, enemy.aura, enemy.codeEnergy, enemy.chargeRatio, enemy.superArmorTimer, enemy.rollCooldown, enemy.slamCooldown, enemy.hissCooldown,
                       p1SummonCd, enemySummonCd, p1HealCd, enemyHealCd, p1HealHot, enemyHealHot)
        lan.send(s)
    }

    private func broadcastEvent(_ ev: String) {
        if mode == .lanHost && lan.isConnected { lan.send("EV:\(ev)") }
    }

    private func resolveFighterAttacks(atk: CatFighter, def: CatFighter, isP1Attacker: Bool, w: Float, h: Float, u: Float) {
        if def.state == .retreat || def.invulnTimer > 0 { return }
        let distX = abs(atk.x - def.x), distY = abs(atk.y - def.y), distZ = abs(atk.z - def.z)
        let dir: Float = atk.facingRight ? 1 : -1
        let facingTarget = (def.x - atk.x) * dir >= -0.05

        if !atk.hitDealtThisState && (atk.state == .melee1 || atk.state == .melee2 || atk.state == .melee3 || atk.state == .airSlash) {
            if atk.stateTimer >= 0.06 && distX < 0.19 && distY < 0.24 && distZ < 0.36 && facingTarget {
                atk.hitDealtThisState = true
                var heavy = (atk.state == .melee3)
                var dmg: Float = atk.state == .melee1 ? 7 : (atk.state == .melee2 ? 9 : (atk.state == .melee3 ? 15 : 10))
                dmg *= atk.meleeDmgMult
                if atk.critBuffTimer > 0 {
                    atk.critBuffTimer = 0; dmg *= 1.5; heavy = true
                    spawnBubble(x: def.x * w, y: CatRenderer.laneToScreenY(def.y, h: h) - u * 1.9,
                                text: "绿影背刺暴击！", bg: HudRenderer.colEmerald, fg: 0xFF0E1720, scale: 1.04)
                }
                applyCombatHit(atk: atk, def: def, isP1Attacker: isP1Attacker, dmg: dmg,
                               knockVx: dir * (heavy ? 0.85 : 0.32), knockVz: heavy ? 0.65 : 0.12,
                               heavy: heavy, isSlash: true, w: w, h: h, u: u)
            }
        }

        if !atk.hitDealtThisState && atk.state == .slamImpact {
            atk.hitDealtThisState = true
            let footY = CatRenderer.laneToScreenY(atk.y, h: h)
            let sx = atk.x * w + dir * u * 0.45
            let aoe = atk.slamAoeMult
            shocks.append(CatRenderer.Shockwave(x: sx, y: footY, maxRadius: u * 2.5 * aoe, color: HudRenderer.colAmber))
            cracks.append(CatRenderer.GroundCrack(x: sx, y: footY, width: u * 1.75 * aoe))
            audio.playGroundSlamImpact(power: atk.breed == .cougarBoss ? 1.0 : 0.8)
            triggerShake(duration: 0.24, intensity: u * 0.18)
            zoomPunch = 0.045; impactHeavy.impactOccurred()
            broadcastEvent(String(format: "SLAM_FX:%.3f:%.3f", atk.x, atk.y))

            if distX < 0.28 * aoe && distY < 0.44 * aoe && def.z < 0.34 {
                let dmg: Float = atk.breed == .cougarBoss ? 24 : 20
                applyCombatHit(atk: atk, def: def, isP1Attacker: isP1Attacker, dmg: dmg,
                               knockVx: dir * 0.92, knockVz: 0.72, heavy: true, isSlash: false, w: w, h: h, u: u)
            }
        }

        if atk.state == .ultimate {
            let expectedTicks = Int(atk.stateTimer / 0.16)
            if expectedTicks > atk.ultHitTicks && atk.ultHitTicks < 5 {
                atk.ultHitTicks = expectedTicks
                if distX < 0.28 && distY < 0.42 {
                    let finisher = atk.ultHitTicks == 5
                    applyCombatHit(atk: atk, def: def, isP1Attacker: isP1Attacker, dmg: finisher ? 16 : 7,
                                   knockVx: dir * (finisher ? 1.15 : 0.25), knockVz: finisher ? 0.85 : 0.18,
                                   heavy: finisher, isSlash: true, w: w, h: h, u: u)
                }
            }
        }
    }

    private func applyCombatHit(atk: CatFighter, def: CatFighter, isP1Attacker: Bool,
                                dmg rawDmg: Float, knockVx: Float, knockVz: Float,
                                heavy: Bool, isSlash: Bool, w: Float, h: Float, u: Float) {
        let hx = def.x * w
        let footY = CatRenderer.laneToScreenY(def.y, h: h)
        let hy = footY - def.z * u * 2.0 - u * 0.72

        if def.state == .hissGuard {
            if def.justGuardWindow {
                audio.playParry(); hitStopTimer = 0.11; triggerShake(duration: 0.22, intensity: u * 0.16)
                zoomPunch = 0.055; impactHeavy.impactOccurred()
                shocks.append(CatRenderer.Shockwave(x: hx, y: hy, maxRadius: u * 2.1, color: HudRenderer.colCyan))
                spawnSparks(x: hx, y: hy, count: 10, color: HudRenderer.colCyan, u: u)
                def.codeEnergy = min(def.maxCodeEnergy, def.codeEnergy + 30)
                atk.takeHit(dmg: 14, knockVx: (knockVx >= 0 ? -1 : 1) * 0.78, knockVz: 0.48, heavy: true)
                spawnBubble(x: hx, y: hy - u * 0.9, text: "精准弹反", bg: HudRenderer.colCyan, fg: 0xFF0E1720, scale: 1.02)
                broadcastEvent(String(format: "PARRY:%.3f:%.3f", def.x, def.y))
                if atk.aura <= 0 { audio.playRetreat(); slowMoTimer = 0.65 }
                return
            } else {
                def.takeHit(dmg: rawDmg * 0.30, knockVx: knockVx * 0.4, knockVz: 0, heavy: false)
                audio.playHitLight(); spawnSparks(x: hx, y: hy, count: 4, color: HudRenderer.colCyan, u: u)
                return
            }
        }

        let dmg = def.z > 0.15 ? rawDmg * 1.15 : rawDmg
        let hadArmor = def.superArmorTimer > 0
        let bossRage = def.takeHit(dmg: dmg, knockVx: knockVx, knockVz: knockVz, heavy: heavy)
        if hadArmor { spawnBubble(x: hx, y: hy - u * 0.9, text: "霸体免疫", bg: 0xFFFFD166, fg: 0xFF111319, scale: 0.88) }
        if bossRage {
            shocks.append(CatRenderer.Shockwave(x: hx, y: footY, maxRadius: u * 2.8, color: HudRenderer.colVermilion))
            triggerShake(duration: 0.32, intensity: u * 0.20)
            spawnBubble(x: hx, y: hy - u * 1.2, text: "护崽狂暴 · 霸体觉醒！", bg: HudRenderer.colVermilion, fg: HudRenderer.colParchment, scale: 1.08)
        }
        atk.codeEnergy = min(atk.maxCodeEnergy, atk.codeEnergy + (heavy ? 14 : 7))

        if isP1Attacker { p1Combo += 1; p1ComboDmg += dmg; p1ComboTimer = 2.0 }
        if isSlash {
            let ang: Float = atk.state == .melee3 ? -40 : Float.random(in: -20...20)
            slashes.append(CatRenderer.SlashEffect(x: hx, y: hy, angleDeg: ang, scale: heavy ? 1.25 : 0.90,
                                                   color: heavy ? HudRenderer.colAmber : HudRenderer.colParchment, facingRight: atk.facingRight))
        }
        spawnSparks(x: hx, y: hy, count: heavy ? 10 : 5, color: heavy ? HudRenderer.colAmber : HudRenderer.colParchment, u: u)
        if heavy {
            audio.playHitHeavy(); hitStopTimer = 0.075; triggerShake(duration: 0.20, intensity: u * 0.16)
            zoomPunch = 0.04; impactHeavy.impactOccurred()
            broadcastEvent(String(format: "HIT_H:%.3f:%.3f:%.3f:%d", def.x, def.y, def.z, atk.facingRight ? 1 : 0))
        } else {
            audio.playHitLight(); hitStopTimer = 0.038; triggerShake(duration: 0.10, intensity: u * 0.08)
            impactLight.impactOccurred()
            broadcastEvent(String(format: "HIT_L:%.3f:%.3f:%.3f:%d", def.x, def.y, def.z, atk.facingRight ? 1 : 0))
        }
        if def.aura <= 0 {
            audio.playRetreat(); hitStopTimer = 0.14; slowMoTimer = 0.65; zoomPunch = 0.08; impactHeavy.impactOccurred()
            if atk.state == .ultimate { ultFinishBannerTimer = 1.25 }
        }
    }

    // CatAiActions
    func onFireLaoWu(_ ai: CatFighter) { fireLaoWu(ai, w: Float(bounds.width), h: Float(bounds.height), u: Float(bounds.height) * 0.160) }
    func onSlam(_ ai: CatFighter) { doSlam(ai, w: Float(bounds.width), h: Float(bounds.height), u: Float(bounds.height) * 0.160) }
    func onHiss(_ ai: CatFighter) { doHiss(ai, w: Float(bounds.width), h: Float(bounds.height), u: Float(bounds.height) * 0.160) }
    func onUltimate(_ ai: CatFighter) { fireUltimate(ai, w: Float(bounds.width), h: Float(bounds.height), u: Float(bounds.height) * 0.160) }
    func onHeal(_ ai: CatFighter) { triggerHealSkill(ai, w: Float(bounds.width), h: Float(bounds.height), u: Float(bounds.height) * 0.160) }
    func onDash() { audio.playDash() }

    private func fireLaoWu(_ cat: CatFighter, w: Float, h: Float, u: Float) {
        let power = cat.releaseLaoWu()
        guard power >= 0 else { return }
        spawnLaoWuWaveVisual(cat, power: power, w: w, h: h, u: u)
        broadcastEvent(String(format: "LAOWU:%d:%.2f", cat === p1 ? 1 : 2, power))
    }

    private func spawnLaoWuWaveVisual(_ cat: CatFighter, power: Float, w: Float, h: Float, u: Float) {
        audio.playLaoWu(pitchMult: cat.pitchMult, power: power)
        let dir: Float = cat.facingRight ? 1 : -1
        let cx = cat.x * w, footY = CatRenderer.laneToScreenY(cat.y, h: h)
        let cy = footY - cat.z * u * 2.0 - u * 0.82
        let col = cat === p1 ? HudRenderer.colAmber : HudRenderer.colVermilion
        var wave = CatRenderer.SonicWave(x: cx + dir * u * 0.72, laneY: cat.y, screenY: cy,
                                         vx: dir * w * (0.68 + 0.34 * power), power: power,
                                         fromLeft: cat === p1, color: col, label: nil, piercing: power > 0.78)
        wave.radius *= cat.sonicScaleMult
        waves.append(wave)
        if power > 0.7 { triggerShake(duration: 0.12, intensity: u * 0.09); impactLight.impactOccurred() }
    }

    private func doSlam(_ cat: CatFighter, w: Float, h: Float, u: Float) {
        if cat.triggerSlam() {
            audio.playSlamVoice(pitchMult: cat.pitchMult)
            broadcastEvent("SLAM_VO:\(cat === p1 ? 1 : 2)")
        }
    }

    private func doHiss(_ cat: CatFighter, w: Float, h: Float, u: Float) {
        let res = cat.triggerHiss()
        if res > 0 {
            audio.playHissVoice(pitchMult: cat.pitchMult)
            let footY = CatRenderer.laneToScreenY(cat.y, h: h)
            if res == 2 {
                shocks.append(CatRenderer.Shockwave(x: cat.x * w, y: footY, maxRadius: u * 1.8, color: HudRenderer.colCyan))
                spawnBubble(x: cat.x * w, y: footY - cat.z * u * 2.0 - u * 1.85, text: "替身哈气脱身！", bg: HudRenderer.colCyan, fg: 0xFF0E1720, scale: 1.0)
                impactLight.impactOccurred()
            }
            broadcastEvent("HISS_VO:\(cat === p1 ? 1 : 2):\(res)")
        }
    }

    private func fireUltimate(_ cat: CatFighter, w: Float, h: Float, u: Float) {
        guard cat.triggerUltimate() else { return }
        audio.playUltimateVoice(pitchMult: cat.pitchMult)
        ultCutinCaster = cat; ultCutinTimer = 0.62; superDim = 1.0; zoomPunch = 0.07
        triggerShake(duration: 0.45, intensity: u * 0.16); impactHeavy.impactOccurred()
        broadcastEvent("ULT:\(cat === p1 ? 1 : 2)")
    }

    private func summonDayunTruck(_ caster: CatFighter, w: Float, h: Float, u: Float) {
        let isP1 = (caster === p1)
        if isP1 { if p1SummonCd > 0 { return }; p1SummonCd = 11.0 }
        else { if enemySummonCd > 0 { return }; enemySummonCd = 11.0 }
        caster.superArmorTimer = 4.0
        spawnTruckVisual(fromLeft: caster.facingRight, laneY: caster.y, targetIsEnemy: isP1, w: w, h: h, u: u)
        broadcastEvent(String(format: "TRUCK:%d:%.3f:%d", caster.facingRight ? 1 : 0, caster.y, isP1 ? 1 : 0))
    }

    private func spawnTruckVisual(fromLeft: Bool, laneY: Float, targetIsEnemy: Bool, w: Float, h: Float, u: Float) {
        audio.playTruckHorn()
        let startX = fromLeft ? -u * 2.2 : w + u * 2.2
        let vx = (fromLeft ? 1 : -1) * w * 1.38
        trucks.append(CatRenderer.DayunTruck(x: startX, laneY: laneY, vx: vx, fromLeft: fromLeft, targetIsEnemy: targetIsEnemy))
        triggerShake(duration: 0.32, intensity: u * 0.14); impactHeavy.impactOccurred()
        spawnBubble(x: fromLeft ? w * 0.22 : w * 0.78, y: CatRenderer.laneToScreenY(laneY, h: h) - u * 2.0,
                    text: "通灵·大运重卡！", bg: HudRenderer.colAmber, fg: 0xFF111319, scale: 1.05)
    }

    private func triggerHealSkill(_ caster: CatFighter, w: Float, h: Float, u: Float) {
        if caster.state == .retreat || caster.state == .hitstun { return }
        let isP1 = (caster === p1)
        if isP1 { if p1HealCd > 0 { return }; p1HealCd = 6.5; p1HealHot = 1.25 }
        else { if enemyHealCd > 0 { return }; enemyHealCd = 6.5; enemyHealHot = 1.25 }
        let amt = 22 * caster.healMult
        caster.aura = min(caster.maxAura, caster.aura + amt)
        caster.codeEnergy = min(caster.maxCodeEnergy, caster.codeEnergy + 15)
        spawnHealVisual(caster, healAmt: Int(round(amt)), w: w, h: h, u: u)
        broadcastEvent("HEAL:\(isP1 ? 1 : 2)")
    }

    private func spawnHealVisual(_ caster: CatFighter, healAmt: Int, w: Float, h: Float, u: Float) {
        audio.playChewVoice(pitchMult: caster.pitchMult)
        let cx = caster.x * w, footY = CatRenderer.laneToScreenY(caster.y, h: h)
        shocks.append(CatRenderer.Shockwave(x: cx, y: footY, maxRadius: u * 1.9, color: HudRenderer.colEmerald))
        spawnSparks(x: cx, y: footY - u * 0.7, count: 10, color: HudRenderer.colEmerald, u: u)
        spawnBubble(x: cx, y: footY - u * 1.9, text: "+\(healAmt)", bg: HudRenderer.colEmerald, fg: 0xFF0B1912, scale: 0.96)
    }

    private func updateEffects(dt: Float, w: Float, h: Float, u: Float, checkWaveHit: Bool) {
        for i in stride(from: waves.count - 1, through: 0, by: -1) {
            waves[i].x += waves[i].vx * dt
            waves[i].radius += u * 0.65 * dt
            waves[i].alpha -= dt * 0.72
            if checkWaveHit && screen == .playing {
                let target = waves[i].fromLeft ? enemy : p1
                let attacker = waves[i].fromLeft ? p1 : enemy
                let tx = target.x * w, dy = abs(waves[i].laneY - target.y)
                let hitRx = u * 0.82 * attacker.sonicScaleMult
                if target.invulnTimer <= 0 && abs(waves[i].x - tx) < hitRx && dy < 0.24 * attacker.sonicScaleMult && target.z < 0.42 {
                    let dmg = 7 + 13 * waves[i].power
                    applyCombatHit(atk: attacker, def: target, isP1Attacker: waves[i].fromLeft, dmg: dmg,
                                   knockVx: (waves[i].vx >= 0 ? 1 : -1) * (0.35 + 0.45 * waves[i].power),
                                   knockVz: waves[i].power > 0.65 ? 0.32 : 0.08,
                                   heavy: waves[i].power > 0.65, isSlash: false, w: w, h: h, u: u)
                    if !waves[i].piercing { waves.remove(at: i); continue }
                    else { waves[i].piercing = false }
                }
            }
            if waves[i].alpha <= 0 || waves[i].x < -120 || waves[i].x > w + 120 { waves.remove(at: i) }
        }

        for i in stride(from: trucks.count - 1, through: 0, by: -1) {
            if trucks[i].sealTimer > 0 { trucks[i].sealTimer = max(0, trucks[i].sealTimer - dt) }
            trucks[i].x += trucks[i].vx * dt
            trucks[i].wheelDeg += dt * 780
            if checkWaveHit && screen == .playing && !trucks[i].hitDealt {
                let target = trucks[i].targetIsEnemy ? enemy : p1
                let attacker = trucks[i].targetIsEnemy ? p1 : enemy
                let tx = target.x * w, dy = abs(trucks[i].laneY - target.y)
                if target.invulnTimer <= 0 && abs(trucks[i].x - tx) < u * 1.75 && dy < 0.45 && target.z < 0.65 {
                    trucks[i].hitDealt = true
                    applyCombatHit(atk: attacker, def: target, isP1Attacker: trucks[i].targetIsEnemy, dmg: 32,
                                   knockVx: (trucks[i].vx >= 0 ? 1 : -1) * 1.35, knockVz: 1.05, heavy: true, isSlash: false, w: w, h: h, u: u)
                    spawnBubble(x: tx, y: CatRenderer.laneToScreenY(target.y, h: h) - u * 1.6,
                                text: "异世界传送启动！！", bg: HudRenderer.colVermilion, fg: HudRenderer.colParchment, scale: 1.05)
                }
            }
            if trucks[i].x < -u * 4.5 || trucks[i].x > w + u * 4.5 { trucks.remove(at: i) }
        }

        for i in stride(from: shocks.count - 1, through: 0, by: -1) {
            shocks[i].radius += (shocks[i].maxRadius - shocks[i].radius) * min(1, dt * 10)
            shocks[i].alpha -= dt * 2.7
            if shocks[i].alpha <= 0 { shocks.remove(at: i) }
        }
        for i in stride(from: slashes.count - 1, through: 0, by: -1) {
            slashes[i].life += dt
            if slashes[i].life >= slashes[i].maxLife { slashes.remove(at: i) }
        }
        for i in stride(from: sparks.count - 1, through: 0, by: -1) {
            sparks[i].life += dt; sparks[i].x += sparks[i].vx * dt; sparks[i].y += sparks[i].vy * dt; sparks[i].vy += 900 * dt
            if sparks[i].life >= sparks[i].maxLife { sparks.remove(at: i) }
        }
        for i in stride(from: cracks.count - 1, through: 0, by: -1) {
            cracks[i].alpha -= dt * 0.25
            if cracks[i].alpha <= 0 { cracks.remove(at: i) }
        }
        for i in stride(from: bubbles.count - 1, through: 0, by: -1) {
            bubbles[i].life += dt; bubbles[i].y += bubbles[i].vy * dt; bubbles[i].vy *= powf(0.18, dt)
            if bubbles[i].life >= bubbles[i].maxLife { bubbles.remove(at: i) }
        }
    }

    private func spawnSparks(x: Float, y: Float, count: Int, color: UInt32, u: Float) {
        if sparks.count > 28 { return }
        for _ in 0..<count {
            let ang = Float.random(in: 0...(Float.pi * 2))
            let spd = u * Float.random(in: 2.5...8.3)
            sparks.append(CatRenderer.HitSpark(x: x, y: y, vx: cos(ang) * spd, vy: sin(ang) * spd - u * 1.2,
                                               size: u * Float.random(in: 0.036...0.068), color: color))
        }
    }

    private func spawnBubble(x: Float, y: Float, text: String, bg: UInt32, fg: UInt32, scale: Float) {
        if bubbles.count >= 3 { bubbles.removeFirst() }
        bubbles.append(CatRenderer.FloatingBubble(x: x, y: y, text: text, bgColor: bg, textColor: fg, scale: scale))
    }

    private func triggerShake(duration: Float, intensity: Float) {
        shakeTimer = max(shakeTimer, duration)
        shakeIntensity = max(shakeIntensity, intensity)
    }

    private func promptJoinIpDialog() {
        guard let vc = hostViewController else { return }
        let alert = UIAlertController(title: "输入房主局域网 IP",
                                      message: "请让安卓或iOS好友先点「创建房间」，再输入屏幕显示的 IP：",
                                      preferredStyle: .alert)
        alert.addTextField { tf in
            tf.placeholder = "例如 192.168.1.105"
            tf.keyboardType = .decimalPad
        }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "连接", style: .default) { [weak self] _ in
            let ip = alert.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !ip.isEmpty { self?.lan.connectToIp(ip) }
        })
        vc.present(alert, animated: true)
    }

    // MARK: - LanMatchDelegate
    func onStatusChanged(_ status: String) {
        DispatchQueue.main.async { self.lanStatusText = status }
    }

    func onConnected(isHost: Bool, peerIp: String) {
        DispatchQueue.main.async {
            self.pktLock.lock(); self.incomingPackets.removeAll(); self.pktLock.unlock()
            self.lanP1Wins = 0; self.lanP2Wins = 0
            self.setupMatch(stage: 0, gameMode: isHost ? .lanHost : .lanGuest)
            self.screen = .playing
            self.lanStatusText = "已连接好友: \(peerIp)"
            self.audio.playLaoWu(pitchMult: 1.03, power: 0.35)
            if !isHost {
                self.lan.send("PICK:\(self.selectedBreedIdx)")
            } else {
                self.lan.send("ROSTER:\(self.p1.breed.rawValue),\(self.enemy.breed.rawValue)")
            }
        }
    }

    func onPacketReceived(_ line: String) {
        pktLock.lock()
        incomingPackets.append(line)
        pktLock.unlock()
    }

    func onDisconnected(_ reason: String) {
        DispatchQueue.main.async {
            self.lanStatusText = reason
            if self.mode == .lanHost || self.mode == .lanGuest {
                self.screen = .lanLobby
                self.setupMatch(stage: 0, gameMode: .arcade1P)
            }
        }
    }

    private func processIncomingPackets(w: Float, h: Float, u: Float) {
        pktLock.lock()
        let batch = incomingPackets
        incomingPackets.removeAll(keepingCapacity: true)
        pktLock.unlock()
        for line in batch { handlePacket(line, w: w, h: h, u: u) }
    }

    private func handlePacket(_ line: String, w: Float, h: Float, u: Float) {
        if mode == .lanHost {
            if line.hasPrefix("MV:") {
                let xy = line.dropFirst(3).split(separator: ",")
                if xy.count >= 2, let x = Float(xy[0]), let y = Float(xy[1]) { remoteMoveX = x; remoteMoveY = y }
            } else if line.hasPrefix("PICK:") {
                if let idx = Int(line.dropFirst(5)) {
                    let all = CatFighter.Breed.allCases
                    let b = all[max(0, min(all.count - 1, idx))]
                    setupLanRoster(p1Breed: p1.breed, enemyBreed: b)
                    lan.send("ROSTER:\(p1.breed.rawValue),\(enemy.breed.rawValue)")
                }
            } else if line == "ACT:JUMP" { enemy.triggerJump() }
            else if line == "ACT:ROLL" { if enemy.triggerRoll(dirX: remoteMoveX, dirY: remoteMoveY) { audio.playDash() } }
            else if line == "ACT:CLAW" { enemy.triggerMelee() }
            else if line == "ACT:LW_DOWN" { enemy.startChargeLaoWu() }
            else if line == "ACT:LW_UP" { fireLaoWu(enemy, w: w, h: h, u: u) }
            else if line == "ACT:SLAM" { doSlam(enemy, w: w, h: h, u: u) }
            else if line == "ACT:HISS" { doHiss(enemy, w: w, h: h, u: u) }
            else if line == "ACT:HEAL" { triggerHealSkill(enemy, w: w, h: h, u: u) }
            else if line == "ACT:ULT" { fireUltimate(enemy, w: w, h: h, u: u) }
            else if line == "ACT:SUMMON" { summonDayunTruck(enemy, w: w, h: h, u: u) }
            else if line == "REMATCH" {
                setupLanRoster(p1Breed: p1.breed, enemyBreed: enemy.breed)
                screen = .playing
                lan.send("REMATCH_OK")
            }
        } else if mode == .lanGuest {
            if line.hasPrefix("ROSTER:") {
                let p = line.dropFirst(7).split(separator: ",")
                if p.count >= 2, let i1 = Int(p[0]), let i2 = Int(p[1]) {
                    let all = CatFighter.Breed.allCases
                    setupLanRoster(p1Breed: all[max(0, min(all.count - 1, i1))], enemyBreed: all[max(0, min(all.count - 1, i2))])
                }
            } else if line.hasPrefix("ST:") {
                let parts = line.dropFirst(3).split(separator: "|")
                if parts.count >= 2 {
                    applySnapshot(p1, csv: String(parts[0]))
                    applySnapshot(enemy, csv: String(parts[1]))
                }
                if parts.count >= 3 { applyGlobalCooldowns(String(parts[2])) }
            } else if line.hasPrefix("EV:") {
                handleGuestEvent(String(line.dropFirst(3)), w: w, h: h, u: u)
            } else if line.hasPrefix("END:P1") {
                parseLanScore(line)
                screen = .defeat
                resultHeadline = "房主\(p1.name) · 获胜（\(lanP1Wins) : \(lanP2Wins)）"
                resultSubline = "你的\(enemy.name)破防撤退了"
            } else if line.hasPrefix("END:P2") {
                parseLanScore(line)
                screen = .victory
                resultHeadline = "\(enemy.name) · 获胜（\(lanP1Wins) : \(lanP2Wins)）"
                resultSubline = "你把房主的\(p1.name)打回屋里了"
            } else if line == "REMATCH_OK" {
                setupLanRoster(p1Breed: p1.breed, enemyBreed: enemy.breed)
                screen = .playing
            }
        }
    }

    private func parseLanScore(_ line: String) {
        let p = line.split(separator: ":")
        if p.count >= 3 {
            let sc = p[2].split(separator: ",")
            if sc.count >= 2, let w1 = Int(sc[0]), let w2 = Int(sc[1]) { lanP1Wins = w1; lanP2Wins = w2 }
        }
    }

    private func applySnapshot(_ cat: CatFighter, csv: String) {
        let p = csv.split(separator: ",")
        guard p.count >= 13 else { return }
        cat.x = Float(p[0]) ?? cat.x
        cat.y = Float(p[1]) ?? cat.y
        cat.z = Float(p[2]) ?? cat.z
        cat.facingRight = p[3] == "1"
        if let ord = Int(p[4]), let st = CatFighter.State(rawValue: ord) { cat.state = st }
        cat.stateTimer = Float(p[5]) ?? cat.stateTimer
        cat.aura = Float(p[6]) ?? cat.aura
        cat.codeEnergy = Float(p[7]) ?? cat.codeEnergy
        cat.chargeRatio = Float(p[8]) ?? cat.chargeRatio
        cat.superArmorTimer = Float(p[9]) ?? cat.superArmorTimer
        cat.rollCooldown = Float(p[10]) ?? cat.rollCooldown
        cat.slamCooldown = Float(p[11]) ?? cat.slamCooldown
        cat.hissCooldown = Float(p[12]) ?? cat.hissCooldown
    }

    private func applyGlobalCooldowns(_ csv: String) {
        let p = csv.split(separator: ",")
        guard p.count >= 6 else { return }
        p1SummonCd = Float(p[0]) ?? p1SummonCd
        enemySummonCd = Float(p[1]) ?? enemySummonCd
        p1HealCd = Float(p[2]) ?? p1HealCd
        enemyHealCd = Float(p[3]) ?? enemyHealCd
        p1HealHot = Float(p[4]) ?? p1HealHot
        enemyHealHot = Float(p[5]) ?? enemyHealHot
    }

    private func handleGuestEvent(_ ev: String, w: Float, h: Float, u: Float) {
        let p = ev.split(separator: ":")
        guard let kind = p.first else { return }
        switch kind {
        case "LAOWU":
            if p.count >= 3, let pw = Float(p[2]) { spawnLaoWuWaveVisual(p[1] == "1" ? p1 : enemy, power: pw, w: w, h: h, u: u) }
        case "SLAM_VO":
            if p.count >= 2 { audio.playSlamVoice(pitchMult: (p[1] == "1" ? p1 : enemy).pitchMult) }
        case "SLAM_FX":
            if p.count >= 3, let fxn = Float(p[1]), let fyn = Float(p[2]) {
                let fx = fxn * w, fy = CatRenderer.laneToScreenY(fyn, h: h)
                shocks.append(CatRenderer.Shockwave(x: fx, y: fy, maxRadius: u * 2.5, color: HudRenderer.colAmber))
                cracks.append(CatRenderer.GroundCrack(x: fx, y: fy, width: u * 1.75))
                audio.playGroundSlamImpact(power: 0.85)
                triggerShake(duration: 0.24, intensity: u * 0.18); zoomPunch = 0.045; impactHeavy.impactOccurred()
            }
        case "HISS_VO":
            if p.count >= 2 {
                let c = p[1] == "1" ? p1 : enemy
                let isSub = p.count >= 3 && p[2] == "2"
                audio.playHissVoice(pitchMult: c.pitchMult)
                if isSub {
                    let fy = CatRenderer.laneToScreenY(c.y, h: h)
                    shocks.append(CatRenderer.Shockwave(x: c.x * w, y: fy, maxRadius: u * 1.8, color: HudRenderer.colCyan))
                    spawnBubble(x: c.x * w, y: fy - u * 1.85, text: "替身哈气脱身！", bg: HudRenderer.colCyan, fg: 0xFF0E1720, scale: 1.0)
                }
            }
        case "HEAL":
            if p.count >= 2 {
                let c = p[1] == "1" ? p1 : enemy
                spawnHealVisual(c, healAmt: Int(round(22 * c.healMult)), w: w, h: h, u: u)
            }
        case "PARRY":
            if p.count >= 3, let pxn = Float(p[1]), let pyn = Float(p[2]) {
                let px = pxn * w, py = CatRenderer.laneToScreenY(pyn, h: h) - u * 0.72
                audio.playParry(); hitStopTimer = 0.10; triggerShake(duration: 0.22, intensity: u * 0.16)
                shocks.append(CatRenderer.Shockwave(x: px, y: py, maxRadius: u * 2.1, color: HudRenderer.colCyan))
                spawnSparks(x: px, y: py, count: 10, color: HudRenderer.colCyan, u: u)
                spawnBubble(x: px, y: py - u, text: "精准弹反", bg: HudRenderer.colCyan, fg: 0xFF0E1720, scale: 1.02)
            }
        case "HIT_H", "HIT_L":
            if p.count >= 5, let x = Float(p[1]), let y = Float(p[2]), let z = Float(p[3]) {
                let heavy = kind == "HIT_H"
                let hx = x * w, hy = CatRenderer.laneToScreenY(y, h: h) - z * u * 2.0 - u * 0.72
                slashes.append(CatRenderer.SlashEffect(x: hx, y: hy, angleDeg: 0, scale: heavy ? 1.25 : 0.90,
                                                       color: heavy ? HudRenderer.colAmber : HudRenderer.colParchment, facingRight: p[4] == "1"))
                spawnSparks(x: hx, y: hy, count: heavy ? 10 : 5, color: heavy ? HudRenderer.colAmber : HudRenderer.colParchment, u: u)
                if heavy { audio.playHitHeavy(); hitStopTimer = 0.07; triggerShake(duration: 0.18, intensity: u * 0.15); impactHeavy.impactOccurred() }
                else { audio.playHitLight(); hitStopTimer = 0.035; impactLight.impactOccurred() }
            }
        case "TRUCK":
            if p.count >= 3, let ly = Float(p[2]) {
                let targetEnemy = p.count >= 4 && p[3] == "1"
                spawnTruckVisual(fromLeft: p[1] == "1", laneY: ly, targetIsEnemy: targetEnemy, w: w, h: h, u: u)
            }
        case "ULT":
            if p.count >= 2 {
                let c = p[1] == "1" ? p1 : enemy
                audio.playUltimateVoice(pitchMult: c.pitchMult)
                ultCutinCaster = c; ultCutinTimer = 0.62; superDim = 1.0; triggerShake(duration: 0.4, intensity: u * 0.16)
            }
        default: break
        }
    }

    // MARK: - Touch Handling
    private func hitCircle(_ r: CGRect, pt: CGPoint) -> Bool {
        let dx = pt.x - r.midX, dy = pt.y - r.midY
        let rad = max(r.width, r.height) * 0.59
        return dx * dx + dy * dy <= rad * rad
    }

    private func updateJoystick(pt: CGPoint) {
        var dx = pt.x - joyBase.x, dy = pt.y - joyBase.y
        let dist = hypot(dx, dy)
        if dist > joyRadius { dx = (dx / dist) * joyRadius; dy = (dy / dist) * joyRadius }
        joyKnob = CGPoint(x: joyBase.x + dx, y: joyBase.y + dy)
        moveInputX = Float(dx / joyRadius); moveInputY = Float(dy / joyRadius)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        let w = Float(bounds.width), h = Float(bounds.height), u = h * 0.160
        for t in touches {
            let pt = t.location(in: self)
            if btnMute.contains(pt) { audio.toggleMute(); continue }

            if screen == .title {
                if btnPrevChar.contains(pt) { cycleBreed(-1) }
                else if btnNextChar.contains(pt) { cycleBreed(1) }
                else if btnArcade.contains(pt) { setupMatch(stage: 0, gameMode: .arcade1P); screen = .playing; audio.playLaoWu(pitchMult: p1.pitchMult, power: 0.35) }
                else if btnLan.contains(pt) { lan.stop(); lanStatusText = "本机 IP · \(LanMatchManager.getLocalIpv4()) · 安卓/iOS 同网直连"; screen = .lanLobby }
                else if btnTraining.contains(pt) { setupMatch(stage: 0, gameMode: .training); screen = .playing; audio.playLaoWu(pitchMult: p1.pitchMult, power: 0.35) }
                continue
            }

            if screen == .lanLobby {
                if btnBack.contains(pt) { lan.stop(); screen = .title }
                else if btnPrevCharLobby.contains(pt) { cycleBreed(-1) }
                else if btnNextCharLobby.contains(pt) { cycleBreed(1) }
                else if btnLanHost.contains(pt) { lan.startHosting() }
                else if btnLanAutoJoin.contains(pt) { lan.startAutoJoin() }
                else if btnLanIpJoin.contains(pt) { promptJoinIpDialog() }
                continue
            }

            if screen != .playing {
                if btnActionPrimary.contains(pt) {
                    if mode == .lanHost { setupLanRoster(p1Breed: p1.breed, enemyBreed: enemy.breed); screen = .playing; lan.send("REMATCH_OK") }
                    else if mode == .lanGuest { lan.send("REMATCH") }
                    else if screen == .stageClear { setupMatch(stage: stageIndex + 1, gameMode: .arcade1P); screen = .playing }
                    else { setupMatch(stage: screen == .defeat ? stageIndex : 0, gameMode: mode); screen = .playing }
                } else if btnActionSecondary.contains(pt) {
                    lan.stop(); setupMatch(stage: 0, gameMode: .arcade1P); screen = .title
                }
                continue
            }

            if btnBack.contains(pt) { lan.stop(); setupMatch(stage: 0, gameMode: .arcade1P); screen = .title; continue }

            if mode == .training {
                if btnDummyMode.contains(pt) {
                    let all = CatAiController.DummyMode.allCases
                    dummyMode = all[(dummyMode.rawValue + 1) % all.count]
                    continue
                }
                if btnFullEnergy.contains(pt) {
                    p1.codeEnergy = p1.maxCodeEnergy
                    p1.rollCooldown = 0; p1.slamCooldown = 0; p1.hissCooldown = 0; p1SummonCd = 0; p1HealCd = 0
                    continue
                }
            }

            let isGuest = (mode == .lanGuest)
            let controlled = isGuest ? enemy : p1

            if hitCircle(btnSummon, pt: pt) { if isGuest { lan.send("ACT:SUMMON") } else { summonDayunTruck(p1, w: w, h: h, u: u) } }
            else if hitCircle(btnChew, pt: pt) { if isGuest { lan.send("ACT:HEAL") } else { triggerHealSkill(p1, w: w, h: h, u: u) } }
            else if pt.x < bounds.width * 0.36 && pt.y > bounds.height * 0.36 && joyTouch == nil { joyTouch = t; updateJoystick(pt: pt) }
            else if hitCircle(btnRoll, pt: pt) { if isGuest { lan.send("ACT:ROLL") } else if p1.triggerRoll(dirX: moveInputX, dirY: moveInputY) { audio.playDash(); impactLight.impactOccurred() } }
            else if hitCircle(btnJump, pt: pt) { if isGuest { lan.send("ACT:JUMP") } else if p1.triggerJump() { impactLight.impactOccurred() } }
            else if hitCircle(btnClaw, pt: pt) { if isGuest { lan.send("ACT:CLAW") } else { p1.triggerMelee() } }
            else if hitCircle(btnLaoWu, pt: pt) {
                activeTouches[ObjectIdentifier(t)] = "LAOWU"
                if isGuest { lan.send("ACT:LW_DOWN") } else { p1.startChargeLaoWu() }
            }
            else if hitCircle(btnSlam, pt: pt) { if isGuest { lan.send("ACT:SLAM") } else { doSlam(p1, w: w, h: h, u: u) } }
            else if hitCircle(btnHiss, pt: pt) { if isGuest { lan.send("ACT:HISS") } else { doHiss(p1, w: w, h: h, u: u) } }
            else if controlled.codeEnergy >= controlled.maxCodeEnergy && hitCircle(btnUlt, pt: pt) {
                if isGuest { lan.send("ACT:ULT") } else { fireUltimate(p1, w: w, h: h, u: u) }
            }
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let jt = joyTouch, touches.contains(jt) { updateJoystick(pt: jt.location(in: self)) }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { finishTouches(touches) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { finishTouches(touches) }

    private func finishTouches(_ touches: Set<UITouch>) {
        let w = Float(bounds.width), h = Float(bounds.height), u = h * 0.160
        for t in touches {
            if t === joyTouch {
                joyTouch = nil; moveInputX = 0; moveInputY = 0; joyKnob = joyBase
            }
            if let tag = activeTouches.removeValue(forKey: ObjectIdentifier(t)), tag == "LAOWU" {
                if mode == .lanGuest { lan.send("ACT:LW_UP") }
                else { fireLaoWu(p1, w: w, h: h, u: u) }
            }
        }
    }

    // MARK: - Draw
    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let w = Float(bounds.width), h = Float(bounds.height)
        guard w > 0 && h > 0 else { return }
        let u = h * 0.160
        let sx: CGFloat = shakeTimer > 0 ? CGFloat(Float.random(in: -1...1) * shakeIntensity) : 0
        let sy: CGFloat = shakeTimer > 0 ? CGFloat(Float.random(in: -1...1) * shakeIntensity) : 0

        ctx.saveGState()
        if zoomPunch > 0.002 {
            let s = CGFloat(1 + zoomPunch)
            ctx.translateBy(x: bounds.width * 0.5, y: bounds.height * 0.55)
            ctx.scaleBy(x: s, y: s)
            ctx.translateBy(x: -bounds.width * 0.5, y: -bounds.height * 0.55)
        }
        ctx.translateBy(x: sx, y: sy)

        renderer.drawStageBackground(ctx, w: Int(w), h: Int(h), stageIndex: stageIndex, superDim: superDim)
        renderer.drawGroundCracks(ctx, cracks: cracks)

        let showBadges = (screen == .playing)
        let p1IsMe = (mode != .lanGuest)
        let p1Label = p1IsMe ? "我方" : "对手"
        let enemyLabel = !p1IsMe ? "我方" : (stageIndex == Self.stageEnemies.count - 1 && mode == .arcade1P ? "BOSS" : "敌方")
        if p1.y <= enemy.y {
            renderer.drawCat(ctx, cat: p1, w: w, h: h, baseU: u, showBadge: showBadges, isFriendly: p1IsMe, badgeLabel: p1Label)
            renderer.drawCat(ctx, cat: enemy, w: w, h: h, baseU: u, showBadge: showBadges, isFriendly: !p1IsMe, badgeLabel: enemyLabel)
        } else {
            renderer.drawCat(ctx, cat: enemy, w: w, h: h, baseU: u, showBadge: showBadges, isFriendly: !p1IsMe, badgeLabel: enemyLabel)
            renderer.drawCat(ctx, cat: p1, w: w, h: h, baseU: u, showBadge: showBadges, isFriendly: p1IsMe, badgeLabel: p1Label)
        }

        renderer.drawDayunTrucks(ctx, trucks: trucks, w: w, h: h, baseU: u)
        renderer.drawEffects(ctx, waves: waves, shocks: shocks, slashes: slashes, sparks: sparks, bubbles: bubbles, u: u)
        ctx.restoreGState()

        let cw = bounds.width, ch = bounds.height
        if screen == .title {
            hud.drawTitleOverlay(ctx, w: cw, h: ch, fps: currentFps, btnArcade: btnArcade, btnLan: btnLan, btnTraining: btnTraining,
                                 btnPrevChar: btnPrevChar, btnNextChar: btnNextChar, selectedCat: previewCat)
        } else if screen == .lanLobby {
            hud.drawLanLobbyOverlay(ctx, w: cw, h: ch, lanStatusText: lanStatusText, btnBack: btnBack, btnLanHost: btnLanHost,
                                    btnLanAutoJoin: btnLanAutoJoin, btnLanIpJoin: btnLanIpJoin, btnPrevChar: btnPrevCharLobby,
                                    btnNextChar: btnNextCharLobby, selectedCat: previewCat)
        } else {
            drawCombatHud(ctx, w: cw, h: ch)
            if ultCutinTimer > 0, let caster = ultCutinCaster {
                hud.drawUltimateCutin(ctx, w: cw, h: ch, progress: 1 - (ultCutinTimer / 0.62), caster: caster, renderer: renderer)
            }
            if ultFinishBannerTimer > 0 { hud.drawUltFinishBanner(ctx, w: cw, h: ch, timer: ultFinishBannerTimer) }
            if screen != .playing {
                hud.drawResultOverlay(ctx, w: cw, h: ch, isDefeat: screen == .defeat, isStageClear: screen == .stageClear,
                                      headline: resultHeadline, subline: resultSubline, btnPrimary: btnActionPrimary, btnSecondary: btnActionSecondary)
            }
        }
        hud.drawMinimalChip(btnMute, label: audio.isMuted ? "静音" : "音效", bg: HudRenderer.colSurface,
                            fg: audio.isMuted ? HudRenderer.colVermilion : HudRenderer.colParchment, textSize: ch * 0.029)
    }

    private func drawCombatHud(_ ctx: CGContext, w: CGFloat, h: CGFloat) {
        let pad = h * 0.042, barW = w * 0.30, barH = h * 0.028
        let isLan = (mode == .lanHost || mode == .lanGuest)
        hud.drawMinimalChip(btnBack, label: "← 返回", bg: HudRenderer.colSurface, fg: HudRenderer.colParchment, textSize: h * 0.029)
        hud.drawAuraInstrument(ctx, cat: p1, x: btnBack.maxX + pad * 0.6, y: pad, w: barW, barH: barH,
                               leftAlign: true, isMeBar: mode != .lanGuest, isLan: isLan, h: h)
        hud.drawAuraInstrument(ctx, cat: enemy, x: btnMute.minX - pad * 0.6 - barW, y: pad, w: barW, barH: barH,
                               leftAlign: false, isMeBar: mode == .lanGuest, isLan: isLan, h: h)

        let topLabel: String = mode == .training ? "TRAINING · \(currentFps) FPS"
            : (isLan ? "P2P · 比分 \(lanP1Wins):\(lanP2Wins) · \(currentFps) FPS"
               : "\(Self.stageNames[stageIndex]) · \(currentFps) FPS")
        hud.drawTopLabel(topLabel, w: w, pad: pad, h: h)

        if mode == .training { hud.drawTrainingToolbar(h: h, btnDummyMode: btnDummyMode, btnFullEnergy: btnFullEnergy, dummyModeLabel: dummyMode.label) }
        if p1Combo >= 2 && mode != .lanGuest { hud.drawComboReadout(combo: p1Combo, totalDmg: p1ComboDmg, pad: pad, h: h) }

        let me = (mode == .lanGuest) ? enemy : p1
        hud.drawVirtualJoystick(ctx, base: joyBase, radius: joyRadius, knob: joyKnob, active: joyTouch != nil)

        let mySumCd = (mode == .lanGuest) ? enemySummonCd : p1SummonCd
        hud.drawCircleKey(ctx, r: btnClaw, iconId: HudRenderer.iconClaw, label: "爪击", accent: HudRenderer.colAmber, cdRatio: 0, filled: true)
        let charging = me.state == .laowuCharge
        hud.drawCircleKey(ctx, r: btnLaoWu, iconId: HudRenderer.iconLaoWu, label: charging ? "\(Int(me.chargeRatio * 100))%" : "老吴",
                          accent: HudRenderer.colAmber, cdRatio: 0, filled: charging)
        hud.drawCircleKey(ctx, r: btnSlam, iconId: HudRenderer.iconSlam, label: me.isGrounded ? "撼地" : "空砸",
                          accent: HudRenderer.colVermilion, cdRatio: me.slamCooldown / 1.05, filled: false)
        let ultReady = me.codeEnergy >= me.maxCodeEnergy
        let ultRemain = 1 - max(0, min(1, me.codeEnergy / me.maxCodeEnergy))
        hud.drawCircleKey(ctx, r: btnUlt, iconId: HudRenderer.iconUlt, label: ultReady ? "觉醒" : "\(Int(me.codeEnergy))%",
                          accent: HudRenderer.colAmber, cdRatio: ultReady ? 0 : ultRemain, filled: ultReady)

        let myHealCd = (mode == .lanGuest) ? enemyHealCd : p1HealCd
        let myHealHot = (mode == .lanGuest) ? enemyHealHot : p1HealHot
        hud.drawCircleKey(ctx, r: btnChew, iconId: HudRenderer.iconHeal, label: myHealHot > 0 ? "回血中" : "回血",
                          accent: HudRenderer.colEmerald, cdRatio: myHealCd / 6.5, filled: myHealHot > 0)
        hud.drawCircleKey(ctx, r: btnSummon, iconId: HudRenderer.iconTruck, label: "大运",
                          accent: HudRenderer.colAmber, cdRatio: mySumCd / 11.0, filled: false)
        let isSub = me.state == .hitstun && me.codeEnergy >= 35
        hud.drawCircleKey(ctx, r: btnHiss, iconId: HudRenderer.iconHiss, label: isSub ? "替身" : "哈气",
                          accent: HudRenderer.colCyan, cdRatio: me.hissCooldown / 0.85, filled: isSub)
        hud.drawCircleKey(ctx, r: btnRoll, iconId: HudRenderer.iconRoll, label: "翻滚",
                          accent: HudRenderer.colCyan, cdRatio: me.rollCooldown / me.rollCdMax, filled: false)
        hud.drawCircleKey(ctx, r: btnJump, iconId: HudRenderer.iconJump, label: "跳跃",
                          accent: HudRenderer.colParchment, cdRatio: 0, filled: false)
    }
}
