//
//  CozyPixelWorldBarItem.swift
//  MTMR — Cozy Pixel World Dynamic Touch Bar Companion
//
//  Native, multi-layer, nearest-neighbor pixel-art Touch Bar ecosystem
//  featuring five original animals (Cat, Rabbit, Bird, Hedgehog, Fox)
//  with independent state machines and a lightweight interaction coordinator.
//  Renders only when no eligible non-Finder user-facing applications are running;
//  automatically unmounts / pauses its timer (0% CPU) when hidden.
//

import AppKit
import Foundation

// MARK: - World Configuration

private struct CozyWorldConfig: Decodable {
    struct Layers: Decodable {
        var cloudSpeedMin: Double = 1.2
        var cloudSpeedMax: Double = 2.6
        var hillParallaxFactor: Double = 0.14
        var windowGlowPeriod: Double = 2.6
        var foliageSwayPeriod: Double = 1.9
        var smokeInterval: Double = 1.5
    }
    struct CatConfig: Decodable {
        var walkSpeed: Double = 12.0
        var minX: Double = 30
        var maxX: Double = 678
        var groundY: Double = 25
    }
    struct EffectsConfig: Decodable {
        var maxFireflies: Int = 10
        var maxLeaves: Int = 5
        var maxButterflies: Int = 3
        var maxWeatherParticles: Int = 32
    }

    var width: Double = 720
    var height: Double = 30
    var fps: Double = 10
    var weather: String = "clear"       // "clear", "rain", "snow"
    var timeOverride: String? = nil     // nil (local time), or "morning" | "afternoon" | "evening" | "night"
    var forceVisible: Bool? = nil       // nil/false (normal Finder-only empty state); true for testing
    var layers: Layers = Layers()
    var cat: CatConfig = CatConfig()
    var effects: EffectsConfig = EffectsConfig()

    static let baseDir: URL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".config/mtmr-touchbar/cozy-world", isDirectory: true)
    static let configURL: URL = baseDir.appendingPathComponent("world.json")
    static let assetsDir: URL = baseDir.appendingPathComponent("assets", isDirectory: true)

    static func load() -> CozyWorldConfig {
        guard let data = try? Data(contentsOf: configURL),
              let cfg = try? JSONDecoder().decode(CozyWorldConfig.self, from: data) else {
            return CozyWorldConfig()
        }
        return cfg
    }
}

// MARK: - Time-of-Day Continuous Atmosphere

private struct AtmospherePalette {
    var skyTop: (CGFloat, CGFloat, CGFloat)
    var skyBottom: (CGFloat, CGFloat, CGFloat)
    var farHill: (CGFloat, CGFloat, CGFloat)
    var nearHill: (CGFloat, CGFloat, CGFloat)
    var cloudTint: (CGFloat, CGFloat, CGFloat)
    var worldDim: CGFloat
    var worldWash: (CGFloat, CGFloat, CGFloat)
    var lightGlow: CGFloat
    var starAlpha: CGFloat
    var isNight: Bool
    var sleepBias: Double
    var sunProgress: CGFloat

    static func lerp(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat {
        a + (b - a) * t
    }

    static func lerp3(_ a: (CGFloat, CGFloat, CGFloat), _ b: (CGFloat, CGFloat, CGFloat), _ t: CGFloat) -> (CGFloat, CGFloat, CGFloat) {
        (lerp(a.0, b.0, t), lerp(a.1, b.1, t), lerp(a.2, b.2, t))
    }

    static func forHour(_ rawHour: Double) -> AtmospherePalette {
        let h = ((rawHour.truncatingRemainder(dividingBy: 24.0)) + 24.0).truncatingRemainder(dividingBy: 24.0)

        struct Keyframe {
            let hour: Double
            let skyTop: (CGFloat, CGFloat, CGFloat)
            let skyBot: (CGFloat, CGFloat, CGFloat)
            let farHill: (CGFloat, CGFloat, CGFloat)
            let nearHill: (CGFloat, CGFloat, CGFloat)
            let cloud: (CGFloat, CGFloat, CGFloat)
            let dim: CGFloat
            let wash: (CGFloat, CGFloat, CGFloat)
            let glow: CGFloat
            let stars: CGFloat
            let sleepBias: Double
        }

        let keys: [Keyframe] = [
            Keyframe(hour: 0.0,
                     skyTop: (14/255, 20/255, 44/255), skyBot: (32/255, 46/255, 84/255),
                     farHill: (36/255, 48/255, 82/255), nearHill: (26/255, 40/255, 62/255),
                     cloud: (96/255, 112/255, 152/255),
                     dim: 0.42, wash: (18/255, 28/255, 62/255), glow: 1.0, stars: 1.0, sleepBias: 0.55),
            Keyframe(hour: 5.0,
                     skyTop: (28/255, 34/255, 68/255), skyBot: (86/255, 82/255, 122/255),
                     farHill: (54/255, 58/255, 92/255), nearHill: (38/255, 48/255, 72/255),
                     cloud: (148/255, 140/255, 168/255),
                     dim: 0.30, wash: (34/255, 36/255, 74/255), glow: 0.85, stars: 0.55, sleepBias: 0.35),
            Keyframe(hour: 7.5,
                     skyTop: (112/255, 168/255, 226/255), skyBot: (250/255, 214/255, 168/255),
                     farHill: (122/255, 158/255, 198/255), nearHill: (86/255, 132/255, 142/255),
                     cloud: (1.0, 0.96, 0.90),
                     dim: 0.04, wash: (1.0, 0.88, 0.72), glow: 0.0, stars: 0.0, sleepBias: 0.14),
            Keyframe(hour: 13.5,
                     skyTop: (74/255, 146/255, 224/255), skyBot: (164/255, 214/255, 244/255),
                     farHill: (102/255, 154/255, 194/255), nearHill: (72/255, 128/255, 112/255),
                     cloud: (1.0, 1.0, 1.0),
                     dim: 0.0, wash: (1.0, 1.0, 1.0), glow: 0.0, stars: 0.0, sleepBias: 0.18),
            Keyframe(hour: 16.75,
                     skyTop: (96/255, 132/255, 196/255), skyBot: (242/255, 196/255, 146/255),
                     farHill: (116/255, 122/255, 156/255), nearHill: (84/255, 104/255, 96/255),
                     cloud: (1.0, 0.90, 0.80),
                     dim: 0.06, wash: (1.0, 0.76, 0.56), glow: 0.35, stars: 0.0, sleepBias: 0.20),
            Keyframe(hour: 18.5,
                     skyTop: (64/255, 48/255, 96/255), skyBot: (240/255, 134/255, 88/255),
                     farHill: (106/255, 72/255, 112/255), nearHill: (72/255, 56/255, 86/255),
                     cloud: (1.0, 0.78, 0.70),
                     dim: 0.16, wash: (146/255, 72/255, 88/255), glow: 0.95, stars: 0.18, sleepBias: 0.28),
            Keyframe(hour: 20.25,
                     skyTop: (24/255, 28/255, 62/255), skyBot: (74/255, 64/255, 108/255),
                     farHill: (48/255, 52/255, 88/255), nearHill: (34/255, 44/255, 70/255),
                     cloud: (118/255, 116/255, 154/255),
                     dim: 0.35, wash: (24/255, 30/255, 68/255), glow: 1.0, stars: 0.85, sleepBias: 0.45),
            Keyframe(hour: 24.0,
                     skyTop: (14/255, 20/255, 44/255), skyBot: (32/255, 46/255, 84/255),
                     farHill: (36/255, 48/255, 82/255), nearHill: (26/255, 40/255, 62/255),
                     cloud: (96/255, 112/255, 152/255),
                     dim: 0.42, wash: (18/255, 28/255, 62/255), glow: 1.0, stars: 1.0, sleepBias: 0.55),
        ]

        var k0 = keys[0]
        var k1 = keys[1]
        for i in 0..<(keys.count - 1) {
            if h >= keys[i].hour && h <= keys[i + 1].hour {
                k0 = keys[i]
                k1 = keys[i + 1]
                break
            }
        }
        let span = max(0.001, k1.hour - k0.hour)
        let rawT = CGFloat((h - k0.hour) / span)
        let t = (1.0 - cos(rawT * .pi)) * 0.5

        let isNight = h >= 19.75 || h < 5.75
        let celestialProg: CGFloat
        if !isNight {
            celestialProg = CGFloat(max(0.0, min(1.0, (h - 5.75) / 14.0)))
        } else {
            let nightHours = h >= 19.75 ? (h - 19.75) : (h + 4.25)
            celestialProg = CGFloat(max(0.0, min(1.0, nightHours / 10.0)))
        }

        return AtmospherePalette(
            skyTop: lerp3(k0.skyTop, k1.skyTop, t),
            skyBottom: lerp3(k0.skyBot, k1.skyBot, t),
            farHill: lerp3(k0.farHill, k1.farHill, t),
            nearHill: lerp3(k0.nearHill, k1.nearHill, t),
            cloudTint: lerp3(k0.cloud, k1.cloud, t),
            worldDim: lerp(k0.dim, k1.dim, t),
            worldWash: lerp3(k0.wash, k1.wash, t),
            lightGlow: lerp(k0.glow, k1.glow, t),
            starAlpha: lerp(k0.stars, k1.stars, t),
            isNight: isNight,
            sleepBias: k0.sleepBias + (k1.sleepBias - k0.sleepBias) * Double(t),
            sunProgress: celestialProg
        )
    }

    static func effectiveHour(override: String?) -> Double {
        if let ov = override?.lowercased() {
            switch ov {
            case "morning": return 7.5
            case "afternoon": return 13.5
            case "evening": return 18.5
            case "night": return 22.5
            default: break
            }
        }
        let comps = Calendar.current.dateComponents([.hour, .minute, .second], from: Date())
        let h = Double(comps.hour ?? 12)
        let m = Double(comps.minute ?? 0)
        let s = Double(comps.second ?? 0)
        return h + m / 60.0 + s / 3600.0
    }
}

// MARK: - Sprite Atlas Cache (Shared, Loaded Once)

private final class CozySpriteAtlas {
    private var images: [String: CGImage] = [:]

    init() {
        reload()
    }

    func reload() {
        images.removeAll()
        let fm = FileManager.default
        let root = CozyWorldConfig.assetsDir
        guard let enumerator = fm.enumerator(at: root, includingPropertiesForKeys: nil) else { return }
        while let url = enumerator.nextObject() as? URL {
            guard url.pathExtension.lowercased() == "png" else { continue }
            let rel = url.path.replacingOccurrences(of: root.path + "/", with: "")
            if let nsImg = NSImage(contentsOf: url),
               let cg = nsImg.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                images[rel] = cg
            }
        }
    }

    subscript(_ key: String) -> CGImage? {
        return images[key]
    }
}

// MARK: - Animal 1: Pixel Cat (Original Main Character — Preserved & Interaction-Aware)

private enum CatBehaviorState {
    case idle
    case walking
    case sleeping
    case stretching
    case lookingAround
    case playing
    case randomIdle
}

private final class PixelCatController {
    var state: CatBehaviorState = .idle
    var x: Double = 340.0
    var facingLeft: Bool = false
    var targetX: Double = 340.0

    var isBusyInInteraction: Bool = false
    var sleepZTimer: Double = 0

    private var stateElapsed: Double = 0
    private var stateDuration: Double = 4.5
    private var animClock: Double = 0
    private var blinkTimer: Double = 2.8
    private var blinkRemaining: Double = 0
    private var lookVariant: Int = 0 // 0=left, 1=right, 2=up

    private var sleepCooldown: Double = 0
    private var playCooldown: Double = 8.0
    private var randomIdleCooldown: Double = 6.0

    var isAvailableForSocial: Bool {
        !isBusyInInteraction && (state == .idle || state == .lookingAround)
    }

    func update(dt: Double, config: CozyWorldConfig, sleepBias: Double, nearbyStimulusX: Double?) {
        stateElapsed += dt
        animClock += dt
        sleepCooldown = max(0, sleepCooldown - dt)
        playCooldown = max(0, playCooldown - dt)
        randomIdleCooldown = max(0, randomIdleCooldown - dt)

        if state == .idle || state == .lookingAround {
            if blinkRemaining > 0 {
                blinkRemaining -= dt
            } else {
                blinkTimer -= dt
                if blinkTimer <= 0 {
                    blinkRemaining = 0.16
                    blinkTimer = Double.random(in: 2.6...5.2)
                }
            }
        } else {
            blinkRemaining = 0
        }

        if !isBusyInInteraction,
           (state == .idle || state == .lookingAround),
           playCooldown <= 0,
           let sx = nearbyStimulusX,
           abs(sx - (x + 7)) < 26 {
            facingLeft = sx < (x + 7)
            if Double.random(in: 0...1) < 0.35 {
                transition(to: .playing, duration: Double.random(in: 1.4...2.2))
                playCooldown = Double.random(in: 15.0...26.0)
                return
            } else if state == .idle {
                lookVariant = 2
                transition(to: .lookingAround, duration: Double.random(in: 1.5...2.4))
                playCooldown = Double.random(in: 6.0...11.0)
                return
            }
        }

        switch state {
        case .walking:
            let speed = config.cat.walkSpeed
            let delta = targetX - x
            if abs(delta) <= speed * dt + 0.5 {
                x = targetX
                if !isBusyInInteraction {
                    transition(to: .idle, duration: Double.random(in: 3.0...6.5))
                } else {
                    transition(to: .lookingAround, duration: 2.4)
                }
            } else {
                let dir: Double = delta >= 0 ? 1.0 : -1.0
                facingLeft = dir < 0
                x += dir * speed * dt
                x = max(config.cat.minX, min(config.cat.maxX, x))
            }

        case .sleeping:
            sleepZTimer += dt
            if stateElapsed >= stateDuration {
                sleepCooldown = Double.random(in: 24.0...44.0)
                transition(to: .stretching, duration: 1.7)
            }

        case .stretching:
            if stateElapsed >= stateDuration {
                transition(to: .idle, duration: Double.random(in: 2.8...5.0))
            }

        case .playing, .lookingAround, .randomIdle:
            if stateElapsed >= stateDuration && !isBusyInInteraction {
                transition(to: .idle, duration: Double.random(in: 2.6...5.5))
            }

        case .idle:
            if stateElapsed >= stateDuration && !isBusyInInteraction {
                chooseNextFromIdle(config: config, sleepBias: sleepBias)
            }
        }
    }

    func faceTowards(_ otherX: Double, lookUp: Bool = false, duration: Double = 2.6) {
        let lookingLeft = otherX < (x + 7)
        facingLeft = lookingLeft
        lookVariant = lookUp ? 2 : (lookingLeft ? 0 : 1)
        transition(to: .lookingAround, duration: duration)
    }

    func approach(_ destX: Double, config: CozyWorldConfig) {
        targetX = max(config.cat.minX, min(config.cat.maxX, destX))
        facingLeft = targetX < x
        transition(to: .walking, duration: 10.0)
    }

    func playBriefly(facing targetX: Double, duration: Double = 1.6) {
        facingLeft = targetX < (x + 7)
        transition(to: .playing, duration: duration)
    }

    func releaseFromInteraction() {
        isBusyInInteraction = false
        if state == .lookingAround || state == .playing {
            transition(to: .idle, duration: Double.random(in: 2.5...5.0))
        }
    }

    func handleUserTap() {
        isBusyInInteraction = false
        switch state {
        case .sleeping:
            sleepCooldown = 20.0
            transition(to: .stretching, duration: 1.6)
        case .idle, .randomIdle, .walking:
            lookVariant = Int.random(in: 0...2)
            transition(to: .lookingAround, duration: 1.8)
        case .lookingAround:
            transition(to: .playing, duration: 1.5)
        case .stretching, .playing:
            break
        }
    }

    private func chooseNextFromIdle(config: CozyWorldConfig, sleepBias: Double) {
        let roll = Double.random(in: 0...1)
        let sleepThreshold = sleepCooldown <= 0 ? sleepBias * 0.45 : 0.0

        if roll < sleepThreshold {
            sleepZTimer = 0.8
            transition(to: .sleeping, duration: Double.random(in: 12.0...22.0))
            return
        }

        let r2 = Double.random(in: 0...1)
        if r2 < 0.46 {
            // Central-weighted village waypoints (cat remains main character of the village green)
            let waypoints: [Double] = [160, 212, 268, 318, 360, 418, 476, 528]
                .filter { $0 >= config.cat.minX && $0 <= config.cat.maxX && abs($0 - x) > 26 && abs($0 - x) < 190 }
            targetX = waypoints.randomElement() ?? Double.random(in: 210...480)
            facingLeft = targetX < x
            transition(to: .walking, duration: 16.0)
        } else if r2 < 0.74 {
            lookVariant = Int.random(in: 0...2)
            transition(to: .lookingAround, duration: Double.random(in: 1.8...3.2))
        } else if randomIdleCooldown <= 0 && r2 < 0.92 {
            randomIdleCooldown = Double.random(in: 11.0...20.0)
            transition(to: .randomIdle, duration: Double.random(in: 2.2...3.4))
        } else {
            transition(to: .idle, duration: Double.random(in: 3.0...5.5))
        }
    }

    private func transition(to next: CatBehaviorState, duration: Double) {
        state = next
        stateElapsed = 0
        stateDuration = duration
        animClock = 0
    }

    func currentSpriteKey() -> String {
        switch state {
        case .idle:
            if blinkRemaining > 0 { return "cat/idle_blink.png" }
            let phase = Int(animClock / 0.85) % 4
            switch phase {
            case 1: return "cat/idle_1.png"
            case 3: return "cat/idle_tail.png"
            default: return "cat/idle_0.png"
            }
        case .walking:
            let frame = Int(animClock * 6.5) % 4
            return "cat/walk_\(frame).png"
        case .sleeping:
            let breath = Int(animClock / 1.35) % 2
            return "cat/sleep_\(breath).png"
        case .stretching:
            let phase = stateElapsed < 0.45 ? 0 : (stateElapsed < 1.35 ? 1 : 0)
            return "cat/stretch_\(phase).png"
        case .lookingAround:
            if blinkRemaining > 0 { return "cat/idle_blink.png" }
            switch lookVariant {
            case 0: return "cat/look_left.png"
            case 1: return "cat/look_right.png"
            default: return "cat/look_up.png"
            }
        case .playing:
            let frame = Int(animClock * 4.5) % 2
            return "cat/play_\(frame).png"
        case .randomIdle:
            let frame = Int(animClock * 2.4) % 2
            return "cat/groom_\(frame).png"
        }
    }

    func shouldFlipHorizontally() -> Bool {
        switch state {
        case .walking, .stretching, .playing:
            return facingLeft
        default:
            return false
        }
    }
}

// MARK: - Animal 2: Rabbit — The Jumper (Garden & Meadow)

private enum RabbitState {
    case idle
    case hopping
    case eating
    case lookingAround
    case resting
    case interacting
}

private final class RabbitController {
    var state: RabbitState = .idle
    var x: Double = 204.0
    var yOffset: Double = 0.0 // Vertical jump arc offset
    var facingLeft: Bool = false
    var isBusyInInteraction: Bool = false

    private let minX: Double = 148.0
    private let maxX: Double = 322.0
    private let flowerSpots: [Double] = [194.0, 288.0, 166.0]

    private var stateElapsed: Double = 0
    private var stateDuration: Double = 3.2
    private var animClock: Double = 0.7 // Staggered phase
    private var earTimer: Double = 1.9
    private var earFrame: Int = 0 // 0=normal, 1=ear_0, 2=ear_1

    private var hopsRemaining: Int = 0
    private var hopPhase: Double = 0
    private var hopStartX: Double = 204.0
    private var hopEndX: Double = 204.0
    private let hopDuration: Double = 0.48
    private var hopPause: Double = 0

    private var hopCooldown: Double = 2.0
    private var eatCooldown: Double = 4.0
    private var restCooldown: Double = 12.0

    var isAvailableForSocial: Bool {
        !isBusyInInteraction && (state == .idle || state == .lookingAround || state == .eating)
    }

    func update(dt: Double, sleepBias: Double, nearbyStimulusX: Double?) {
        stateElapsed += dt
        animClock += dt
        hopCooldown = max(0, hopCooldown - dt)
        eatCooldown = max(0, eatCooldown - dt)
        restCooldown = max(0, restCooldown - dt)

        // Independent ear movement while idle or interacting
        if state == .idle || state == .interacting {
            earTimer -= dt
            if earTimer <= 0 {
                if earFrame == 0 {
                    earFrame = Bool.random() ? 1 : 2
                    earTimer = Double.random(in: 0.45...0.95)
                } else {
                    earFrame = 0
                    earTimer = Double.random(in: 1.8...3.8)
                }
            }
        } else {
            earFrame = 0
        }

        // Notice nearby leaf or butterfly
        if !isBusyInInteraction && state == .idle,
           let sx = nearbyStimulusX, abs(sx - (x + 5)) < 24, Double.random(in: 0...1) < 0.04 {
            facingLeft = sx < (x + 5)
            transition(to: .lookingAround, duration: Double.random(in: 1.4...2.2))
            return
        }

        switch state {
        case .hopping:
            if hopPause > 0 {
                hopPause -= dt
                yOffset = 0
                return
            }
            hopPhase += dt / hopDuration
            if hopPhase >= 1.0 {
                x = hopEndX
                yOffset = 0
                hopsRemaining -= 1
                if hopsRemaining > 0 {
                    setupNextSingleHop()
                    hopPause = Double.random(in: 0.12...0.24)
                } else {
                    hopCooldown = Double.random(in: 4.5...9.5)
                    if isBusyInInteraction {
                        transition(to: .interacting, duration: 3.0)
                    } else {
                        transition(to: .lookingAround, duration: Double.random(in: 1.4...2.5))
                    }
                }
            } else {
                // Smooth horizontal ease + clean pixel hop arc
                let t = hopPhase
                x = hopStartX + (hopEndX - hopStartX) * t
                yOffset = -sin(t * .pi) * 3.2
            }

        case .eating, .lookingAround, .resting:
            yOffset = 0
            if stateElapsed >= stateDuration && !isBusyInInteraction {
                if state == .resting {
                    restCooldown = Double.random(in: 22.0...40.0)
                } else if state == .eating {
                    eatCooldown = Double.random(in: 10.0...18.0)
                }
                transition(to: .idle, duration: Double.random(in: 2.5...5.2))
            }

        case .interacting:
            yOffset = 0

        case .idle:
            yOffset = 0
            if stateElapsed >= stateDuration && !isBusyInInteraction {
                chooseNextFromIdle(sleepBias: sleepBias)
            }
        }
    }

    private func chooseNextFromIdle(sleepBias: Double) {
        let roll = Double.random(in: 0...1)
        if restCooldown <= 0 && roll < sleepBias * 0.42 {
            transition(to: .resting, duration: Double.random(in: 8.0...15.0))
            return
        }

        let r = Double.random(in: 0...1)
        if hopCooldown <= 0 && r < 0.40 {
            // Short energetic 1–3 hop burst (never constant jumping)
            hopsRemaining = Int.random(in: 1...3)
            let goRight: Bool
            if x < minX + 24 { goRight = true }
            else if x > maxX - 24 { goRight = false }
            else { goRight = Bool.random() }
            facingLeft = !goRight
            setupNextSingleHop()
            transition(to: .hopping, duration: 5.0)
        } else if eatCooldown <= 0 && r < 0.68 {
            // If near a flower/grass patch, nibble right there
            let nearFlower = flowerSpots.contains { abs($0 - x) < 28 }
            if nearFlower || Double.random(in: 0...1) < 0.45 {
                transition(to: .eating, duration: Double.random(in: 2.4...4.2))
            } else {
                transition(to: .lookingAround, duration: Double.random(in: 1.5...2.8))
            }
        } else if r < 0.88 {
            facingLeft = Bool.random()
            transition(to: .lookingAround, duration: Double.random(in: 1.5...2.8))
        } else {
            transition(to: .idle, duration: Double.random(in: 2.8...5.5))
        }
    }

    private func setupNextSingleHop(targetOverride: Double? = nil) {
        hopPhase = 0
        hopPause = 0
        hopStartX = x
        if let ov = targetOverride {
            let step = max(-18.0, min(18.0, ov - x))
            facingLeft = step < 0
            hopEndX = max(minX, min(maxX, x + step))
        } else {
            let dir: Double = facingLeft ? -1.0 : 1.0
            let dist = Double.random(in: 11.0...17.0)
            let candidate = x + dir * dist
            if candidate < minX || candidate > maxX {
                facingLeft.toggle()
                hopEndX = max(minX, min(maxX, x - dir * dist))
            } else {
                hopEndX = candidate
            }
        }
    }

    func hopTowards(_ targetX: Double) {
        let clamped = max(minX, min(maxX, targetX))
        let dist = abs(clamped - x)
        if dist < 12 {
            faceTowards(targetX)
            return
        }
        facingLeft = clamped < x
        hopsRemaining = max(1, min(3, Int((dist / 15.0).rounded())))
        setupNextSingleHop(targetOverride: clamped)
        transition(to: .hopping, duration: 4.0)
    }

    func faceTowards(_ otherX: Double) {
        facingLeft = otherX < (x + 5)
        yOffset = 0
        transition(to: .interacting, duration: 3.0)
    }

    func releaseFromInteraction() {
        isBusyInInteraction = false
        yOffset = 0
        transition(to: .idle, duration: Double.random(in: 2.5...5.0))
    }

    func handleUserTap() {
        isBusyInInteraction = false
        hopsRemaining = 1
        setupNextSingleHop()
        transition(to: .hopping, duration: 1.5)
    }

    private func transition(to next: RabbitState, duration: Double) {
        state = next
        stateElapsed = 0
        stateDuration = duration
        animClock = 0
    }

    func currentSpriteKey() -> String {
        switch state {
        case .idle:
            if earFrame == 1 { return "rabbit/ear_0.png" }
            if earFrame == 2 { return "rabbit/ear_1.png" }
            return "rabbit/idle_0.png"
        case .hopping:
            if hopPause > 0 { return "rabbit/hop_0.png" }
            if hopPhase < 0.18 { return "rabbit/hop_0.png" }
            if hopPhase < 0.80 { return "rabbit/hop_1.png" }
            return "rabbit/hop_2.png"
        case .eating:
            let f = Int(animClock * 3.4) % 2
            return "rabbit/eat_\(f).png"
        case .lookingAround:
            return "rabbit/look_0.png"
        case .resting:
            let f = Int(animClock / 1.45) % 2
            return "rabbit/rest_\(f).png"
        case .interacting:
            if earFrame == 1 { return "rabbit/ear_0.png" }
            return Int(animClock / 1.1) % 2 == 0 ? "rabbit/look_0.png" : "rabbit/idle_0.png"
        }
    }
}

// MARK: - Animal 3: Bird — The Flyer (Upper Sky, Trees, Roofs & Fences)

private enum BirdState {
    case perching
    case lookingAround
    case takingOff
    case flying
    case landing
}

private struct BirdPerch {
    let x: Double
    let y: Double
    let isForeground: Bool // false = distant tree/roof canopy; true = fence/low meadow near animals
}

private final class BirdController {
    var state: BirdState = .perching
    var x: Double = 392.0
    var y: Double = 4.0
    var facingLeft: Bool = false
    var isForegroundLayer: Bool = false
    var isBusyInInteraction: Bool = false

    private let perches: [BirdPerch] = [
        BirdPerch(x: 28, y: 1, isForeground: false),    // West Oak canopy
        BirdPerch(x: 128, y: 2, isForeground: false),   // Cottage A roof
        BirdPerch(x: 154, y: 12, isForeground: true),   // West Fence post
        BirdPerch(x: 310, y: 1, isForeground: false),   // Central Oak canopy
        BirdPerch(x: 392, y: 4, isForeground: false),   // Cottage B roof
        BirdPerch(x: 416, y: 12, isForeground: true),   // East Fence post
        BirdPerch(x: 556, y: 2, isForeground: false),   // East Cottage A2 roof
        BirdPerch(x: 652, y: 1, isForeground: false),   // Far-East Oak canopy
    ]

    private var stateElapsed: Double = 0
    private var stateDuration: Double = 5.5
    private var animClock: Double = 1.3 // Staggered phase

    private var startX: Double = 392.0
    private var startY: Double = 4.0
    private var destPerch = BirdPerch(x: 392, y: 4, isForeground: false)
    private var flightProgress: Double = 0
    private var flightDuration: Double = 2.6
    private var flightArcLift: Double = 4.0

    var isAvailableForSocial: Bool {
        !isBusyInInteraction && (state == .perching || state == .lookingAround)
    }

    func update(dt: Double, isNight: Bool) {
        stateElapsed += dt
        animClock += dt

        switch state {
        case .perching, .lookingAround:
            if stateElapsed >= stateDuration && !isBusyInInteraction {
                if isNight && Double.random(in: 0...1) < 0.72 {
                    // At night, mostly stay perched calmly in the village canopies
                    state = Bool.random() ? .perching : .lookingAround
                    stateElapsed = 0
                    stateDuration = Double.random(in: 6.0...12.0)
                    return
                }
                if state == .perching && Double.random(in: 0...1) < 0.42 {
                    facingLeft.toggle()
                    transition(to: .lookingAround, duration: Double.random(in: 1.8...3.6))
                } else {
                    // Pick a new scenic perch (preferring upper background trees & roofs)
                    let candidates = perches.filter { abs($0.x - x) > 45 }
                    let chosen = candidates.randomElement() ?? perches[0]
                    beginFlight(to: chosen)
                }
            }

        case .takingOff:
            y = startY - stateElapsed * 4.0
            if stateElapsed >= stateDuration {
                startX = x
                startY = y
                flightProgress = 0
                isForegroundLayer = destPerch.isForeground || Double.random(in: 0...1) < 0.35
                transition(to: .flying, duration: flightDuration)
            }

        case .flying:
            flightProgress += dt / max(0.6, flightDuration)
            if flightProgress >= 1.0 {
                x = destPerch.x
                y = destPerch.y
                isForegroundLayer = destPerch.isForeground
                transition(to: .landing, duration: 0.24)
            } else {
                let t = flightProgress
                // Smooth ease-in-out horizontal cruise + gentle undulating wave
                let smoothT = t * t * (3.0 - 2.0 * t)
                x = startX + (destPerch.x - startX) * smoothT
                let baseLine = startY + (destPerch.y - startY) * smoothT
                let arc = -sin(t * .pi) * flightArcLift
                let flutter = sin(t * .pi * 5.0) * 0.7
                y = max(0.0, min(20.0, baseLine + arc + flutter))
            }

        case .landing:
            x = destPerch.x
            y = destPerch.y
            if stateElapsed >= stateDuration {
                let dur = isBusyInInteraction ? 3.5 : Double.random(in: 4.5...9.5)
                transition(to: .perching, duration: dur)
            }
        }
    }

    func flyToInteractionSpot(near targetX: Double, logicalWidth: Double) {
        let clampedX = max(40.0, min(logicalWidth - 40.0, targetX))
        let spot = BirdPerch(x: clampedX, y: 17.5, isForeground: true)
        beginFlight(to: spot)
    }

    func flyAwayToHighPerch() {
        isBusyInInteraction = false
        let high = perches.filter { !$0.isForeground && abs($0.x - x) > 55 }
        beginFlight(to: high.randomElement() ?? perches[0])
    }

    func handleUserTap() {
        isBusyInInteraction = false
        if state == .perching || state == .lookingAround {
            let candidates = perches.filter { abs($0.x - x) > 60 }
            beginFlight(to: candidates.randomElement() ?? perches[0])
        }
    }

    private func beginFlight(to perch: BirdPerch) {
        destPerch = perch
        startX = x
        startY = y
        facingLeft = perch.x < x
        let dist = hypot(perch.x - x, perch.y - y)
        flightDuration = max(1.1, min(4.2, dist / 62.0))
        flightArcLift = min(6.5, max(2.2, dist / 55.0))
        transition(to: .takingOff, duration: 0.22)
    }

    private func transition(to next: BirdState, duration: Double) {
        state = next
        stateElapsed = 0
        stateDuration = duration
        animClock = 0
    }

    func currentSpriteKey() -> String {
        switch state {
        case .perching:
            return Int(animClock / 1.6) % 3 == 1 ? "bird/perch_1.png" : "bird/perch_0.png"
        case .lookingAround:
            return "bird/perch_look.png"
        case .takingOff, .landing:
            return "bird/takeoff.png"
        case .flying:
            let f = Int(animClock * 11.0) % 4
            return "bird/fly_\(f).png"
        }
    }
}

// MARK: - Animal 4: Hedgehog — The Calm Foreground Wanderer

private enum HedgehogState {
    case idle
    case walking
    case sniffing
    case curling
    case curled
    case uncurling
}

private final class HedgehogController {
    var state: HedgehogState = .idle
    var x: Double = 88.0
    var facingLeft: Bool = false
    var isBusyInInteraction: Bool = false

    private let minX: Double = 46.0
    private let maxX: Double = 248.0
    private let walkSpeed: Double = 3.8 // Slow, calm foreground wanderer

    private var targetX: Double = 88.0
    private var stateElapsed: Double = 0
    private var stateDuration: Double = 4.8
    private var animClock: Double = 2.1 // Staggered phase
    private var curlCooldown: Double = 10.0

    var isAvailableForSocial: Bool {
        !isBusyInInteraction && (state == .idle || state == .walking || state == .sniffing)
    }

    func update(dt: Double, sleepBias: Double) {
        stateElapsed += dt
        animClock += dt
        curlCooldown = max(0, curlCooldown - dt)

        switch state {
        case .walking:
            let delta = targetX - x
            if abs(delta) <= walkSpeed * dt + 0.3 {
                x = targetX
                if Double.random(in: 0...1) < 0.65 {
                    transition(to: .sniffing, duration: Double.random(in: 2.2...4.0))
                } else {
                    transition(to: .idle, duration: Double.random(in: 3.5...6.5))
                }
            } else {
                let dir: Double = delta >= 0 ? 1.0 : -1.0
                facingLeft = dir < 0
                x += dir * walkSpeed * dt
                x = max(minX, min(maxX, x))
            }

        case .curling:
            if stateElapsed >= stateDuration {
                transition(to: .curled, duration: Double.random(in: 5.5...11.0))
            }

        case .curled:
            if stateElapsed >= stateDuration {
                curlCooldown = Double.random(in: 20.0...36.0)
                transition(to: .uncurling, duration: 0.65)
            }

        case .uncurling:
            if stateElapsed >= stateDuration {
                transition(to: .idle, duration: Double.random(in: 2.5...5.0))
            }

        case .sniffing:
            if stateElapsed >= stateDuration && !isBusyInInteraction {
                transition(to: .idle, duration: Double.random(in: 3.0...6.0))
            }

        case .idle:
            if stateElapsed >= stateDuration && !isBusyInInteraction {
                chooseNextFromIdle(sleepBias: sleepBias)
            }
        }
    }

    private func chooseNextFromIdle(sleepBias: Double) {
        let roll = Double.random(in: 0...1)
        if curlCooldown <= 0 && roll < (0.14 + sleepBias * 0.24) {
            transition(to: .curling, duration: 0.55)
            return
        }

        let r = Double.random(in: 0...1)
        if r < 0.45 {
            // Short, unhurried exploration near fences & wildflowers
            let step = Double.random(in: 18.0...44.0) * (Bool.random() ? 1.0 : -1.0)
            var nextX = x + step
            if nextX < minX || nextX > maxX {
                nextX = max(minX, min(maxX, x - step))
            }
            targetX = nextX
            facingLeft = targetX < x
            transition(to: .walking, duration: 16.0)
        } else if r < 0.78 {
            transition(to: .sniffing, duration: Double.random(in: 2.4...4.2))
        } else {
            transition(to: .idle, duration: Double.random(in: 3.8...7.0))
        }
    }

    func sniffAndAcknowledge(towards otherX: Double) {
        facingLeft = otherX < (x + 5)
        transition(to: .sniffing, duration: 3.0)
    }

    func curlBrieflyShy() {
        transition(to: .curling, duration: 0.5)
    }

    func releaseFromInteraction() {
        isBusyInInteraction = false
        if state == .sniffing {
            transition(to: .idle, duration: Double.random(in: 2.8...5.2))
        }
    }

    func handleUserTap() {
        isBusyInInteraction = false
        if state == .curled {
            transition(to: .uncurling, duration: 0.6)
        } else {
            transition(to: .curling, duration: 0.5)
        }
    }

    private func transition(to next: HedgehogState, duration: Double) {
        state = next
        stateElapsed = 0
        stateDuration = duration
        animClock = 0
    }

    func currentSpriteKey() -> String {
        switch state {
        case .idle:
            return Int(animClock / 1.2) % 2 == 0 ? "hedgehog/idle_0.png" : "hedgehog/idle_1.png"
        case .walking:
            let f = Int(animClock * 4.2) % 3
            return "hedgehog/walk_\(f).png"
        case .sniffing:
            let f = Int(animClock * 3.0) % 2
            return "hedgehog/sniff_\(f).png"
        case .curling, .uncurling:
            return "hedgehog/curl_0.png"
        case .curled:
            return "hedgehog/curl_1.png"
        }
    }
}

// MARK: - Animal 5: Fox — The Curious Village Observer

private enum FoxState {
    case idle
    case walking
    case sitting
    case lookingAround
    case sleeping
}

private final class FoxController {
    var state: FoxState = .sitting
    var x: Double = 522.0
    var facingLeft: Bool = true
    var isBusyInInteraction: Bool = false
    var sleepZTimer: Double = 0

    private let minX: Double = 360.0
    private let maxX: Double = 668.0
    private let walkSpeed: Double = 10.5

    private var targetX: Double = 522.0
    private var stateElapsed: Double = 0
    private var stateDuration: Double = 5.0
    private var animClock: Double = 3.1 // Staggered phase
    private var tailTimer: Double = 2.2
    private var tailSwishActive: Bool = false
    private var blinkTimer: Double = 3.6
    private var blinkRemaining: Double = 0
    private var sleepCooldown: Double = 6.0

    var isAvailableForSocial: Bool {
        !isBusyInInteraction && (state == .idle || state == .sitting || state == .lookingAround)
    }

    func update(dt: Double, sleepBias: Double, nearbyStimulusX: Double?) {
        stateElapsed += dt
        animClock += dt
        sleepCooldown = max(0, sleepCooldown - dt)

        // Independent tail movement while standing or sitting
        if state == .idle || state == .sitting {
            tailTimer -= dt
            if tailTimer <= 0 {
                tailSwishActive.toggle()
                tailTimer = tailSwishActive ? Double.random(in: 0.55...1.05) : Double.random(in: 2.0...4.2)
            }
        } else {
            tailSwishActive = false
        }

        // Natural soft eye blink
        if state == .idle {
            if blinkRemaining > 0 {
                blinkRemaining -= dt
            } else {
                blinkTimer -= dt
                if blinkTimer <= 0 {
                    blinkRemaining = 0.16
                    blinkTimer = Double.random(in: 3.0...5.8)
                }
            }
        } else {
            blinkRemaining = 0
        }

        // Notice passing firefly or falling leaf
        if !isBusyInInteraction && (state == .idle || state == .sitting),
           let sx = nearbyStimulusX, abs(sx - (x + 8)) < 26, Double.random(in: 0...1) < 0.03 {
            facingLeft = sx < (x + 8)
            transition(to: .lookingAround, duration: Double.random(in: 1.6...2.6))
            return
        }

        switch state {
        case .walking:
            let delta = targetX - x
            if abs(delta) <= walkSpeed * dt + 0.5 {
                x = targetX
                if isBusyInInteraction {
                    transition(to: .sitting, duration: 3.2)
                } else {
                    transition(to: Bool.random() ? .sitting : .idle, duration: Double.random(in: 4.0...7.5))
                }
            } else {
                let dir: Double = delta >= 0 ? 1.0 : -1.0
                facingLeft = dir < 0
                x += dir * walkSpeed * dt
                x = max(minX, min(maxX, x))
            }

        case .sleeping:
            sleepZTimer += dt
            if stateElapsed >= stateDuration {
                sleepCooldown = Double.random(in: 26.0...48.0)
                transition(to: .sitting, duration: Double.random(in: 3.5...6.0))
            }

        case .sitting, .lookingAround, .idle:
            if stateElapsed >= stateDuration && !isBusyInInteraction {
                chooseNext(sleepBias: sleepBias)
            }
        }
    }

    private func chooseNext(sleepBias: Double) {
        let roll = Double.random(in: 0...1)
        if sleepCooldown <= 0 && roll < sleepBias * 0.42 {
            sleepZTimer = 0.5
            transition(to: .sleeping, duration: Double.random(in: 12.0...22.0))
            return
        }

        let r = Double.random(in: 0...1)
        if r < 0.36 {
            // Calm stroll around east village cottages & trees
            let spots: [Double] = [434, 488, 526, 578, 616, 654].filter { abs($0 - x) > 28 }
            targetX = spots.randomElement() ?? 526
            facingLeft = targetX < x
            transition(to: .walking, duration: 15.0)
        } else if r < 0.66 {
            facingLeft = Bool.random()
            transition(to: .sitting, duration: Double.random(in: 4.5...8.5))
        } else if r < 0.86 {
            transition(to: .lookingAround, duration: Double.random(in: 2.0...3.4))
        } else {
            transition(to: .idle, duration: Double.random(in: 3.0...5.5))
        }
    }

    func approachAndObserve(_ destX: Double, faceX: Double) {
        targetX = max(minX, min(maxX, destX))
        if abs(targetX - x) < 12 {
            facingLeft = faceX < (x + 8)
            transition(to: .lookingAround, duration: 3.2)
        } else {
            facingLeft = targetX < x
            transition(to: .walking, duration: 10.0)
        }
    }

    func releaseFromInteraction() {
        isBusyInInteraction = false
        transition(to: .sitting, duration: Double.random(in: 3.5...6.5))
    }

    func handleUserTap() {
        isBusyInInteraction = false
        if state == .sleeping {
            sleepCooldown = 18.0
            transition(to: .sitting, duration: 3.5)
        } else {
            facingLeft.toggle()
            transition(to: .lookingAround, duration: 2.2)
        }
    }

    private func transition(to next: FoxState, duration: Double) {
        state = next
        stateElapsed = 0
        stateDuration = duration
        animClock = 0
    }

    func currentSpriteKey() -> String {
        switch state {
        case .idle:
            if blinkRemaining > 0 { return "fox/idle_blink.png" }
            return tailSwishActive ? "fox/idle_1.png" : "fox/idle_0.png"
        case .walking:
            let f = Int(animClock * 5.8) % 4
            return "fox/walk_\(f).png"
        case .sitting:
            return tailSwishActive ? "fox/sit_tail.png" : "fox/sit_0.png"
        case .lookingAround:
            return "fox/look_0.png"
        case .sleeping:
            let f = Int(animClock / 1.5) % 2
            return "fox/sleep_\(f).png"
        }
    }
}

// MARK: - Lightweight Animal Interaction Coordinator

private enum SocialInteractionKind {
    case catAndRabbit
    case catAndBird
    case rabbitAndHedgehog
    case foxAndCat
}

private struct ActiveSocialInteraction {
    let kind: SocialInteractionKind
    var elapsed: Double = 0
    var duration: Double
    var phaseTriggered: Bool = false
}

private final class AnimalInteractionCoordinator {
    private var active: ActiveSocialInteraction?
    private var cooldown: Double = 9.0 // First interaction waits naturally

    func update(
        dt: Double,
        config: CozyWorldConfig,
        isNight: Bool,
        cat: PixelCatController,
        rabbit: RabbitController,
        bird: BirdController,
        hedgehog: HedgehogController,
        fox: FoxController
    ) {
        if var cur = active {
            cur.elapsed += dt
            switch cur.kind {
            case .catAndRabbit:
                if !cur.phaseTriggered && cur.elapsed > 1.2 {
                    cur.phaseTriggered = true
                    cat.faceTowards(rabbit.x, duration: 2.6)
                    rabbit.faceTowards(cat.x)
                }
                if cur.elapsed >= cur.duration {
                    cat.releaseFromInteraction()
                    rabbit.releaseFromInteraction()
                    finishInteraction()
                    return
                }

            case .catAndBird:
                // Cat watches the bird land nearby; rare playful hop once bird lands
                cat.faceTowards(bird.x, lookUp: bird.y < 14, duration: 1.5)
                if !cur.phaseTriggered && bird.state == .perching && cur.elapsed > 1.6 {
                    cur.phaseTriggered = true
                    if Double.random(in: 0...1) < 0.45 {
                        cat.playBriefly(facing: bird.x, duration: 1.4)
                    }
                }
                if cur.elapsed >= cur.duration {
                    bird.flyAwayToHighPerch()
                    cat.releaseFromInteraction()
                    finishInteraction()
                    return
                }

            case .rabbitAndHedgehog:
                if !cur.phaseTriggered && cur.elapsed > 1.3 {
                    cur.phaseTriggered = true
                    rabbit.faceTowards(hedgehog.x)
                    if Double.random(in: 0...1) < 0.3 {
                        hedgehog.curlBrieflyShy()
                    } else {
                        hedgehog.sniffAndAcknowledge(towards: rabbit.x)
                    }
                }
                if cur.elapsed >= cur.duration {
                    rabbit.releaseFromInteraction()
                    hedgehog.releaseFromInteraction()
                    finishInteraction()
                    return
                }

            case .foxAndCat:
                if !cur.phaseTriggered && fox.state != .walking {
                    cur.phaseTriggered = true
                    cat.faceTowards(fox.x, duration: 2.8)
                    fox.facingLeft = cat.x < fox.x
                }
                if cur.elapsed >= cur.duration {
                    fox.releaseFromInteraction()
                    cat.releaseFromInteraction()
                    finishInteraction()
                    return
                }
            }
            active = cur
            return
        }

        cooldown -= dt
        if cooldown > 0 { return }

        // Evaluate natural, uncommon interaction opportunities
        var candidates: [SocialInteractionKind] = []

        if cat.isAvailableForSocial && rabbit.isAvailableForSocial && abs(cat.x - rabbit.x) < 130 {
            candidates.append(.catAndRabbit)
        }
        if !isNight && cat.isAvailableForSocial && bird.isAvailableForSocial {
            candidates.append(.catAndBird)
        }
        if rabbit.isAvailableForSocial && hedgehog.isAvailableForSocial && abs(rabbit.x - hedgehog.x) < 120 {
            candidates.append(.rabbitAndHedgehog)
        }
        if cat.isAvailableForSocial && fox.isAvailableForSocial && abs(fox.x - cat.x) < 210 {
            candidates.append(.foxAndCat)
        }

        guard let picked = candidates.randomElement() else {
            cooldown = Double.random(in: 5.0...9.0)
            return
        }

        switch picked {
        case .catAndRabbit:
            cat.isBusyInInteraction = true
            rabbit.isBusyInInteraction = true
            let politeX = rabbit.x + (cat.x < rabbit.x ? -28.0 : 28.0)
            if abs(cat.x - rabbit.x) > 42 {
                cat.approach(politeX, config: config)
            } else {
                cat.faceTowards(rabbit.x, duration: 3.2)
            }
            rabbit.faceTowards(cat.x)
            active = ActiveSocialInteraction(kind: .catAndRabbit, duration: Double.random(in: 3.6...5.0))

        case .catAndBird:
            cat.isBusyInInteraction = true
            bird.isBusyInInteraction = true
            let landingOffset: Double = cat.x > (config.width * 0.5) ? -28.0 : 30.0
            bird.flyToInteractionSpot(near: cat.x + landingOffset, logicalWidth: config.width)
            cat.faceTowards(bird.x, lookUp: true, duration: 4.0)
            active = ActiveSocialInteraction(kind: .catAndBird, duration: Double.random(in: 4.5...6.2))

        case .rabbitAndHedgehog:
            rabbit.isBusyInInteraction = true
            hedgehog.isBusyInInteraction = true
            let politeX = hedgehog.x + (rabbit.x < hedgehog.x ? -22.0 : 22.0)
            rabbit.hopTowards(politeX)
            hedgehog.sniffAndAcknowledge(towards: rabbit.x)
            active = ActiveSocialInteraction(kind: .rabbitAndHedgehog, duration: Double.random(in: 3.5...4.8))

        case .foxAndCat:
            fox.isBusyInInteraction = true
            cat.isBusyInInteraction = true
            let politeX = max(365.0, cat.x + (fox.x < cat.x ? -32.0 : 32.0))
            fox.approachAndObserve(politeX, faceX: cat.x)
            cat.faceTowards(fox.x, duration: 4.5)
            active = ActiveSocialInteraction(kind: .foxAndCat, duration: Double.random(in: 4.5...6.2))
        }
    }

    private func finishInteraction() {
        active = nil
        cooldown = Double.random(in: 16.0...30.0)
    }
}

// MARK: - Ambient Particle Models

private struct CloudEntity {
    var x: Double
    var y: Double
    var speed: Double
    var spriteKey: String
}

private struct StarEntity {
    var x: Int
    var y: Int
    var phase: Double
    var period: Double
}

private struct SmokePuff {
    var x: Double
    var y: Double
    var age: Double
    var maxAge: Double
    var drift: Double
}

private struct FireflyEntity {
    var baseX: Double
    var baseY: Double
    var phase: Double
    var speed: Double
}

private struct DriftingActor {
    var x: Double
    var y: Double
    var vx: Double
    var vy: Double
    var phase: Double
    var isButterfly: Bool
    var age: Double
    var maxAge: Double
}

private struct SleepZParticle {
    var x: Double
    var y: Double
    var age: Double
    var maxAge: Double
}

private struct WeatherDrop {
    var x: Double
    var y: Double
    var speed: Double
    var phase: Double
}

// MARK: - Layered Pixel-Art Renderer View

private final class CozyPixelWorldView: NSView {
    private var config = CozyWorldConfig.load()
    private let atlas = CozySpriteAtlas()

    // Five village residents + lightweight social coordinator
    private let cat = PixelCatController()
    private let rabbit = RabbitController()
    private let bird = BirdController()
    private let hedgehog = HedgehogController()
    private let fox = FoxController()
    private let interactions = AnimalInteractionCoordinator()

    private var timer: Timer?
    private var lastTick = CACurrentMediaTime()
    private var elapsed: Double = 0
    private var configCheckAccum: Double = 0
    private var lastConfigMtime: Date?

    // Layer 1 & 2 state
    private var clouds: [CloudEntity] = []
    private var stars: [StarEntity] = []
    private var hillScroll: Double = 0
    private var smoothCamOffset: Double = 0

    // Layer 3 chimney smoke
    private var smokePuffs: [SmokePuff] = []
    private var smokeSpawnA: Double = 0.4
    private var smokeSpawnB: Double = 1.1
    private var smokeSpawnC: Double = 1.8

    // Layer 6 ambient effects
    private var fireflies: [FireflyEntity] = []
    private var dayActors: [DriftingActor] = []
    private var actorSpawnTimer: Double = 3.0
    private var sleepZs: [SleepZParticle] = []
    private var weatherDrops: [WeatherDrop] = []

    var onUserTap: (() -> Void)?

    private let logicalHeight: Int = 30
    private var logicalWidth: Int { max(160, Int(config.width)) }

    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.masksToBounds = true
        layer?.backgroundColor = NSColor.clear.cgColor
        setupInitialEntities()
        installTapGesture()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        stopAnimating()
    }

    private func installTapGesture() {
        let tap = NSClickGestureRecognizer(target: self, action: #selector(handleDirectTap(_:)))
        tap.allowedTouchTypes = .direct
        addGestureRecognizer(tap)
    }

    @objc private func handleDirectTap(_ sender: NSClickGestureRecognizer) {
        let loc = sender.location(in: self)
        let tapX = Double(loc.x / max(1.0, bounds.width)) * Double(logicalWidth)

        // Gently nudge the animal closest to where the user tapped
        let distances: [(Double, () -> Void)] = [
            (abs((cat.x + 7) - tapX), { [weak self] in self?.cat.handleUserTap() }),
            (abs((rabbit.x + 5) - tapX), { [weak self] in self?.rabbit.handleUserTap() }),
            (abs((bird.x + 4) - tapX), { [weak self] in self?.bird.handleUserTap() }),
            (abs((hedgehog.x + 5) - tapX), { [weak self] in self?.hedgehog.handleUserTap() }),
            (abs((fox.x + 8) - tapX), { [weak self] in self?.fox.handleUserTap() }),
        ]
        if let nearest = distances.min(by: { $0.0 < $1.0 }) {
            nearest.1()
        }
        onUserTap?()
    }

    private func setupInitialEntities() {
        let w = Double(logicalWidth)
        // Natural distributed starting zones across the 720pt panorama (never lined up in a row)
        hedgehog.x = 88.0          // West foreground flowers & fencing
        rabbit.x = 204.0           // West garden meadow near Cottage A
        cat.x = 340.0              // Central village green (main character)
        cat.targetX = cat.x
        bird.x = 392.0             // Perched high on Cottage B roof
        bird.y = 4.0
        fox.x = 524.0              // East village near trees & Cottage A2

        clouds = [
            CloudEntity(x: w * 0.04, y: 2, speed: 1.25, spriteKey: "sky/cloud_m.png"),
            CloudEntity(x: w * 0.18, y: 5, speed: 1.85, spriteKey: "sky/cloud_s.png"),
            CloudEntity(x: w * 0.33, y: 1, speed: 1.05, spriteKey: "sky/cloud_l.png"),
            CloudEntity(x: w * 0.50, y: 4, speed: 1.65, spriteKey: "sky/cloud_m.png"),
            CloudEntity(x: w * 0.66, y: 2, speed: 1.15, spriteKey: "sky/cloud_l.png"),
            CloudEntity(x: w * 0.82, y: 5, speed: 2.05, spriteKey: "sky/cloud_s.png"),
            CloudEntity(x: w * 0.94, y: 3, speed: 1.45, spriteKey: "sky/cloud_m.png"),
        ]

        let starCount = max(8, logicalWidth / 38)
        stars = (0..<starCount).map { i in
            let sx = Int(((Double(i) + 0.5) / Double(starCount)) * w) + ((i * 17) % 15) - 7
            let sy = 1 + ((i * 3) % 6)
            return StarEntity(
                x: max(4, min(logicalWidth - 6, sx)),
                y: sy,
                phase: Double(i) * 0.91,
                period: 2.2 + Double(i % 5) * 0.42
            )
        }

        let ffCount = max(5, config.effects.maxFireflies)
        fireflies = (0..<ffCount).map { i in
            let bx = 28.0 + (Double(i) + 0.5) / Double(ffCount) * max(100.0, w - 56.0)
            let by = 13.0 + Double((i * 3) % 5)
            return FireflyEntity(
                baseX: bx,
                baseY: by,
                phase: Double(i) * 1.15,
                speed: 0.75 + Double(i % 4) * 0.12
            )
        }

        weatherDrops = (0..<max(12, config.effects.maxWeatherParticles)).map { i in
            WeatherDrop(
                x: Double((i * 29) % logicalWidth),
                y: Double((i * 7) % logicalHeight),
                speed: Double.random(in: 14...24),
                phase: Double(i) * 0.7
            )
        }
    }

    func startAnimating() {
        guard timer == nil else { return }
        reloadConfigIfChanged(force: true)
        lastTick = CACurrentMediaTime()
        let fps = max(4.0, min(15.0, config.fps))
        let t = Timer(timeInterval: 1.0 / fps, repeats: true) { [weak self] _ in
            self?.step()
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        needsDisplay = true
    }

    func stopAnimating() {
        timer?.invalidate()
        timer = nil
    }

    private func reloadConfigIfChanged(force: Bool = false) {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: CozyWorldConfig.configURL.path),
              let mtime = attrs[.modificationDate] as? Date else {
            return
        }
        if force || mtime != lastConfigMtime {
            lastConfigMtime = mtime
            config = CozyWorldConfig.load()
        }
    }

    private func nearestStimulus(to targetX: Double, atmos: AtmospherePalette) -> Double? {
        if let actor = dayActors.first(where: { abs($0.x - targetX) < 28 }) {
            return actor.x
        }
        if atmos.lightGlow > 0.7 {
            for ff in fireflies {
                let fx = ff.baseX + sin(elapsed * ff.speed + ff.phase) * 9.0
                if abs(fx - targetX) < 24 {
                    return fx
                }
            }
        }
        return nil
    }

    private func step() {
        let now = CACurrentMediaTime()
        let dt = min(0.25, max(0.01, now - lastTick))
        lastTick = now
        elapsed += dt

        configCheckAccum += dt
        if configCheckAccum >= 2.0 {
            configCheckAccum = 0
            reloadConfigIfChanged()
        }

        let w = Double(logicalWidth)
        let hour = AtmospherePalette.effectiveHour(override: config.timeOverride)
        let atmos = AtmospherePalette.forHour(hour)

        // Layer 1: Drift clouds gently
        for i in clouds.indices {
            clouds[i].x += clouds[i].speed * dt
            if clouds[i].x > w + 12 {
                clouds[i].x = -34
                clouds[i].y = Double(Int.random(in: 1...5))
            }
        }

        // Layer 2: Subtle ambient hill parallax + gentle cat-linked offset
        hillScroll = (hillScroll + 0.35 * config.layers.hillParallaxFactor * dt).truncatingRemainder(dividingBy: 140.0)
        let targetCam = ((cat.x / w) - 0.5) * 6.0
        smoothCamOffset += (targetCam - smoothCamOffset) * min(1.0, dt * 1.8)

        // Layer 3: Staggered chimney smoke wisps
        smokeSpawnA -= dt
        if smokeSpawnA <= 0 {
            smokeSpawnA = config.layers.smokeInterval * Double.random(in: 0.85...1.45)
            smokePuffs.append(SmokePuff(x: 137, y: 6, age: 0, maxAge: 3.4, drift: Double.random(in: 0.6...1.4)))
        }
        smokeSpawnB -= dt
        if smokeSpawnB <= 0 {
            smokeSpawnB = config.layers.smokeInterval * Double.random(in: 1.1...1.8)
            smokePuffs.append(SmokePuff(x: 389, y: 8, age: 0, maxAge: 3.0, drift: Double.random(in: 0.5...1.2)))
        }
        smokeSpawnC -= dt
        if smokeSpawnC <= 0 && logicalWidth >= 560 {
            smokeSpawnC = config.layers.smokeInterval * Double.random(in: 0.95...1.65)
            smokePuffs.append(SmokePuff(x: 565, y: 6, age: 0, maxAge: 3.2, drift: Double.random(in: 0.6...1.3)))
        }
        for i in smokePuffs.indices {
            smokePuffs[i].age += dt
            smokePuffs[i].y -= 2.0 * dt
            smokePuffs[i].x += smokePuffs[i].drift * dt
        }
        smokePuffs.removeAll { $0.age >= $0.maxAge }

        // Layer 6: Daytime butterflies / falling leaves
        if !atmos.isNight {
            actorSpawnTimer -= dt
            if actorSpawnTimer <= 0 && dayActors.count < (config.effects.maxLeaves + config.effects.maxButterflies) {
                actorSpawnTimer = Double.random(in: 4.5...9.5)
                let spawnButterfly = Double.random(in: 0...1) < 0.38
                if spawnButterfly {
                    let fromLeft = Bool.random()
                    dayActors.append(DriftingActor(
                        x: fromLeft ? -4 : w + 4,
                        y: Double.random(in: 9...18),
                        vx: fromLeft ? Double.random(in: 6.5...10.5) : -Double.random(in: 6.5...10.5),
                        vy: 0,
                        phase: Double.random(in: 0...6.28),
                        isButterfly: true,
                        age: 0,
                        maxAge: 28.0
                    ))
                } else {
                    let treeXs: [Double] = [30, 224, 304, 466, 650, 694].filter { $0 < w - 12 }
                    let tx = treeXs.randomElement() ?? (w * 0.5)
                    dayActors.append(DriftingActor(
                        x: tx + Double.random(in: -4...6),
                        y: 10,
                        vx: Double.random(in: -2.2...3.2),
                        vy: Double.random(in: 2.2...3.4),
                        phase: Double.random(in: 0...6.28),
                        isButterfly: false,
                        age: 0,
                        maxAge: 7.0
                    ))
                }
            }
        }
        for i in dayActors.indices {
            dayActors[i].age += dt
            dayActors[i].x += dayActors[i].vx * dt
            if dayActors[i].isButterfly {
                dayActors[i].y += sin(elapsed * 4.5 + dayActors[i].phase) * 3.5 * dt
                dayActors[i].y = max(6, min(20, dayActors[i].y))
            } else {
                dayActors[i].x += sin(elapsed * 2.6 + dayActors[i].phase) * 2.4 * dt
                dayActors[i].y += dayActors[i].vy * dt
            }
        }
        dayActors.removeAll { $0.age >= $0.maxAge || $0.y > 24.5 || $0.x < -12 || $0.x > w + 12 }

        // Optional weather drops
        let weatherMode = config.weather.lowercased()
        if weatherMode == "rain" || weatherMode == "snow" {
            for i in weatherDrops.indices {
                if weatherMode == "rain" {
                    weatherDrops[i].y += weatherDrops[i].speed * 1.9 * dt
                    weatherDrops[i].x -= weatherDrops[i].speed * 0.45 * dt
                } else {
                    weatherDrops[i].y += weatherDrops[i].speed * 0.35 * dt
                    weatherDrops[i].x += sin(elapsed * 1.8 + weatherDrops[i].phase) * 3.2 * dt
                }
                if weatherDrops[i].y > Double(logicalHeight) {
                    weatherDrops[i].y = -3
                    weatherDrops[i].x = Double.random(in: 0...w)
                }
                if weatherDrops[i].x < -3 { weatherDrops[i].x = w + 2 }
                if weatherDrops[i].x > w + 3 { weatherDrops[i].x = -2 }
            }
        }

        // Layer 5: Shared interaction coordinator + 5 independent animal state machines
        interactions.update(
            dt: dt,
            config: config,
            isNight: atmos.isNight,
            cat: cat,
            rabbit: rabbit,
            bird: bird,
            hedgehog: hedgehog,
            fox: fox
        )

        cat.update(dt: dt, config: config, sleepBias: atmos.sleepBias, nearbyStimulusX: nearestStimulus(to: cat.x + 7, atmos: atmos))
        rabbit.update(dt: dt, sleepBias: atmos.sleepBias, nearbyStimulusX: nearestStimulus(to: rabbit.x + 5, atmos: atmos))
        bird.update(dt: dt, isNight: atmos.isNight)
        hedgehog.update(dt: dt, sleepBias: atmos.sleepBias)
        fox.update(dt: dt, sleepBias: atmos.sleepBias, nearbyStimulusX: nearestStimulus(to: fox.x + 8, atmos: atmos))

        // Tiny floating Z particles while cat or fox sleeps
        if cat.state == .sleeping && cat.sleepZTimer >= 2.1 {
            cat.sleepZTimer = 0
            sleepZs.append(SleepZParticle(x: cat.x + 10, y: 15, age: 0, maxAge: 2.2))
        }
        if fox.state == .sleeping && fox.sleepZTimer >= 2.5 {
            fox.sleepZTimer = 0
            sleepZs.append(SleepZParticle(x: fox.x + 11, y: 15, age: 0, maxAge: 2.2))
        }
        for i in sleepZs.indices {
            sleepZs[i].age += dt
            sleepZs[i].y -= 2.6 * dt
            sleepZs[i].x += sin(elapsed * 2.2 + sleepZs[i].age) * 1.2 * dt
        }
        sleepZs.removeAll { $0.age >= $0.maxAge }

        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.saveGState()
        ctx.interpolationQuality = .none
        ctx.setShouldAntialias(false)

        let w = bounds.width
        let h = bounds.height
        let scaleX = w / CGFloat(logicalWidth)
        let scaleY = h / CGFloat(logicalHeight)
        ctx.scaleBy(x: scaleX, y: scaleY)

        let hour = AtmospherePalette.effectiveHour(override: config.timeOverride)
        let atmos = AtmospherePalette.forHour(hour)

        // ------------------------------------------------------------------
        // LAYER 1: SKY GRADIENT, CELESTIAL BODIES, STARS & CLOUDS
        // ------------------------------------------------------------------
        for row in 0..<logicalHeight {
            let t = CGFloat(min(1.0, Double(row) / 23.0))
            let rgb = AtmospherePalette.lerp3(atmos.skyTop, atmos.skyBottom, t)
            ctx.setFillColor(CGColor(srgbRed: rgb.0, green: rgb.1, blue: rgb.2, alpha: 1.0))
            ctx.fill(CGRect(x: 0, y: row, width: logicalWidth, height: 1))
        }

        if atmos.starAlpha > 0.05 {
            for s in stars {
                let tw = sin((elapsed / s.period) * 2.0 * .pi + s.phase)
                let key = tw > 0.55 ? "sky/star_1.png" : "sky/star_0.png"
                let alpha = atmos.starAlpha * (tw > 0.55 ? 0.95 : 0.65)
                drawSprite(key, at: CGPoint(x: s.x, y: s.y), in: ctx, alpha: alpha)
            }
        }

        let celX = 24.0 + Double(atmos.sunProgress) * Double(logicalWidth - 56)
        let arcHeight = sin(Double(atmos.sunProgress) * .pi)
        let celY = 8.0 - arcHeight * 6.5
        if atmos.isNight {
            drawSprite("sky/moon.png", at: CGPoint(x: Int(celX.rounded()), y: Int(celY.rounded())), in: ctx, alpha: 0.95)
        } else {
            drawSprite("sky/sun.png", at: CGPoint(x: Int(celX.rounded()), y: Int(celY.rounded())), in: ctx, alpha: 0.95)
        }

        for c in clouds {
            drawTintedSprite(c.spriteKey, at: CGPoint(x: Int(c.x.rounded()), y: Int(c.y.rounded())), in: ctx, tint: atmos.cloudTint, alpha: atmos.isNight ? 0.62 : 0.92)
        }

        // ------------------------------------------------------------------
        // LAYER 2: DISTANT SCENERY (Subtle Parallax Hills)
        // ------------------------------------------------------------------
        let farOffset = Int((hillScroll * 0.6 + smoothCamOffset * 0.45).rounded())
        let nearOffset = Int((hillScroll * 1.1 + smoothCamOffset * 0.9).rounded())
        drawTiledTintedSprite("hills/far_hills.png", y: 9, offsetX: farOffset, in: ctx, tint: atmos.farHill)
        drawTiledTintedSprite("hills/near_hills.png", y: 10, offsetX: nearOffset, in: ctx, tint: atmos.nearHill)

        // ------------------------------------------------------------------
        // LAYER 3: VILLAGE ENVIRONMENT (Independent Staggered Timers)
        // ------------------------------------------------------------------
        let swayA = Int((elapsed / max(0.8, config.layers.foliageSwayPeriod)).rounded(.down)) % 2
        let swayB = Int(((elapsed + 0.7) / (max(0.8, config.layers.foliageSwayPeriod) * 1.28)).rounded(.down)) % 2
        let swayC = Int(((elapsed + 1.3) / (max(0.8, config.layers.foliageSwayPeriod) * 1.55)).rounded(.down)) % 2

        let glowA = Int((elapsed / max(1.0, config.layers.windowGlowPeriod)).rounded(.down)) % 2
        let glowB = Int(((elapsed + 1.1) / (max(1.0, config.layers.windowGlowPeriod) * 1.2)).rounded(.down)) % 2

        let cottageAKey = atmos.lightGlow > 0.45 ? "village/cottage_a_glow\(glowA).png" : "village/cottage_a_day.png"
        let cottageBKey = atmos.lightGlow > 0.45 ? "village/cottage_b_glow\(glowB).png" : "village/cottage_b_day.png"
        let lampKey = atmos.lightGlow > 0.45 ? "village/lamp_glow\(glowA).png" : "village/lamp_day.png"

        for p in smokePuffs {
            let progress = p.age / p.maxAge
            let alpha = CGFloat(max(0.0, (1.0 - progress) * 0.65))
            let key = progress < 0.45 ? "effects/smoke_0.png" : "effects/smoke_1.png"
            drawSprite(key, at: CGPoint(x: Int(p.x.rounded()), y: Int(p.y.rounded())), in: ctx, alpha: alpha)
        }

        // Far-west woodland & garden edge
        drawSprite("village/pine_\(swayB).png", at: CGPoint(x: 8, y: 8), in: ctx)
        drawSprite("village/oak_\(swayA).png", at: CGPoint(x: 24, y: 6), in: ctx)
        drawSprite("village/fence.png", at: CGPoint(x: 46, y: 19), in: ctx)
        drawSprite("village/flower_\(swayC).png", at: CGPoint(x: 66, y: 22), in: ctx)
        drawSprite("village/lamp_\(atmos.lightGlow > 0.45 ? "glow\(glowB)" : "day").png", at: CGPoint(x: 80, y: 10), in: ctx)
        drawSprite("village/bush_\(swayA).png", at: CGPoint(x: 94, y: 20), in: ctx)

        // West village cluster — Cottage A
        drawSprite(cottageAKey, at: CGPoint(x: 118, y: 7), in: ctx)
        drawSprite("village/fence.png", at: CGPoint(x: 148, y: 19), in: ctx)
        drawSprite("village/grass_\(swayB).png", at: CGPoint(x: 168, y: 22), in: ctx)
        drawSprite(lampKey, at: CGPoint(x: 184, y: 10), in: ctx)
        drawSprite("village/flower_b_\(swayA).png", at: CGPoint(x: 198, y: 22), in: ctx)
        drawSprite("village/oak_\(swayB).png", at: CGPoint(x: 218, y: 6), in: ctx)

        // Central open village meadow & Moss-Roof Cottage B
        drawSprite("village/bush_\(swayC).png", at: CGPoint(x: 242, y: 20), in: ctx)
        drawSprite("village/grass_\(swayA).png", at: CGPoint(x: 268, y: 22), in: ctx)
        drawSprite("village/flower_\(swayB).png", at: CGPoint(x: 292, y: 22), in: ctx)
        drawSprite("village/oak_\(swayC).png", at: CGPoint(x: 304, y: 6), in: ctx)
        drawSprite("village/pine_\(swayA).png", at: CGPoint(x: 326, y: 8), in: ctx)
        drawSprite("village/grass_\(swayC).png", at: CGPoint(x: 348, y: 22), in: ctx)
        drawSprite("village/lamp_\(atmos.lightGlow > 0.45 ? "glow\(glowA)" : "day").png", at: CGPoint(x: 364, y: 10), in: ctx)
        drawSprite(cottageBKey, at: CGPoint(x: 384, y: 9), in: ctx)
        drawSprite("village/fence.png", at: CGPoint(x: 410, y: 19), in: ctx)
        drawSprite("village/flower_b_\(swayC).png", at: CGPoint(x: 432, y: 22), in: ctx)
        drawSprite("village/bush_\(swayB).png", at: CGPoint(x: 448, y: 20), in: ctx)
        drawSprite("village/oak_\(swayA).png", at: CGPoint(x: 466, y: 6), in: ctx)

        // East village cluster — Second Terracotta Cottage & orchard
        drawSprite("village/grass_\(swayB).png", at: CGPoint(x: 494, y: 22), in: ctx)
        drawSprite("village/flower_\(swayA).png", at: CGPoint(x: 514, y: 22), in: ctx)
        drawSprite("village/pine_\(swayC).png", at: CGPoint(x: 528, y: 8), in: ctx)
        let cottageA2Key = atmos.lightGlow > 0.45 ? "village/cottage_a_glow\(glowB).png" : "village/cottage_a_day.png"
        drawSprite(cottageA2Key, at: CGPoint(x: 546, y: 7), in: ctx)
        drawSprite("village/fence.png", at: CGPoint(x: 576, y: 19), in: ctx)
        drawSprite("village/lamp_\(atmos.lightGlow > 0.45 ? "glow\(glowB)" : "day").png", at: CGPoint(x: 598, y: 10), in: ctx)
        drawSprite("village/flower_b_\(swayB).png", at: CGPoint(x: 612, y: 22), in: ctx)
        drawSprite("village/bush_\(swayA).png", at: CGPoint(x: 628, y: 20), in: ctx)

        // Far-east woodland framing
        drawSprite("village/oak_\(swayB).png", at: CGPoint(x: 646, y: 6), in: ctx)
        drawSprite("village/grass_\(swayC).png", at: CGPoint(x: 668, y: 22), in: ctx)
        drawSprite("village/pine_\(swayA).png", at: CGPoint(x: 682, y: 8), in: ctx)
        drawSprite("village/oak_\(swayC).png", at: CGPoint(x: 696, y: 6), in: ctx)

        // Bird in upper background canopy / roofs (behind twilight wash for natural depth)
        if !bird.isForegroundLayer {
            drawSprite(bird.currentSpriteKey(), at: CGPoint(x: Int(bird.x.rounded()), y: Int(bird.y.rounded())), in: ctx, flipX: bird.facingLeft)
        }

        // ------------------------------------------------------------------
        // LAYER 4: FOREGROUND GROUND PLATFORM
        // ------------------------------------------------------------------
        var gx = 0
        while gx < logicalWidth {
            drawSprite("ground/ground_tile.png", at: CGPoint(x: gx, y: 24), in: ctx)
            gx += 40
        }

        // Subtle atmospheric lighting wash over background village & ground at dusk/night
        if atmos.worldDim > 0.01 {
            ctx.setFillColor(CGColor(
                srgbRed: atmos.worldWash.0,
                green: atmos.worldWash.1,
                blue: atmos.worldWash.2,
                alpha: atmos.worldDim * 0.72
            ))
            ctx.fill(CGRect(x: 0, y: 6, width: logicalWidth, height: logicalHeight - 6))
        }

        // Warm soft pixel light halos around glowing windows & village lanterns
        if atmos.lightGlow > 0.45 {
            let haloA = atmos.lightGlow * (glowA == 0 ? 0.14 : 0.19)
            let haloB = atmos.lightGlow * (glowB == 0 ? 0.14 : 0.19)
            ctx.setFillColor(CGColor(srgbRed: 1.0, green: 0.82, blue: 0.36, alpha: haloA))
            ctx.fill(CGRect(x: 124, y: 18, width: 14, height: 6))
            ctx.fill(CGRect(x: 182, y: 10, width: 10, height: 8))
            ctx.fill(CGRect(x: 362, y: 10, width: 10, height: 8))
            ctx.setFillColor(CGColor(srgbRed: 1.0, green: 0.82, blue: 0.36, alpha: haloB))
            ctx.fill(CGRect(x: 78, y: 10, width: 10, height: 8))
            ctx.fill(CGRect(x: 390, y: 18, width: 10, height: 6))
            ctx.fill(CGRect(x: 552, y: 18, width: 14, height: 6))
            ctx.fill(CGRect(x: 596, y: 10, width: 10, height: 8))
        }

        // ------------------------------------------------------------------
        // LAYER 5: FIVE VILLAGE ANIMALS (Natural Depth Order)
        // ------------------------------------------------------------------
        let baseGroundY = Int(config.cat.groundY)

        // Mid-ground: Fox (east village) -> Rabbit (west garden) -> Cat (main character)
        drawSprite(fox.currentSpriteKey(),
                   at: CGPoint(x: Int(fox.x.rounded()), y: baseGroundY - 11),
                   in: ctx,
                   flipX: fox.facingLeft)

        drawSprite(rabbit.currentSpriteKey(),
                   at: CGPoint(x: Int(rabbit.x.rounded()), y: Int((Double(baseGroundY - 10) + rabbit.yOffset).rounded())),
                   in: ctx,
                   flipX: rabbit.facingLeft)

        drawSprite(cat.currentSpriteKey(),
                   at: CGPoint(x: Int(cat.x.rounded()), y: baseGroundY - 11),
                   in: ctx,
                   flipX: cat.shouldFlipHorizontally())

        // Foreground plane: Hedgehog wandering slightly closer to viewer near flowers & fences
        drawSprite(hedgehog.currentSpriteKey(),
                   at: CGPoint(x: Int(hedgehog.x.rounded()), y: baseGroundY - 6),
                   in: ctx,
                   flipX: hedgehog.facingLeft)

        // Subtle foreground grass tips overlapping feet/shadows for depth
        let fgGrassSpots: [(Int, Int)] = [(62, swayA), (156, swayB), (212, swayC), (336, swayA), (442, swayB), (566, swayC), (642, swayA)]
        for (fx, sw) in fgGrassSpots where fx < logicalWidth - 8 {
            drawSprite("village/fg_grass_\(sw).png", at: CGPoint(x: fx, y: baseGroundY - 1), in: ctx, alpha: atmos.isNight ? 0.65 : 0.90)
        }

        // Bird in foreground air / fence / low meadow
        if bird.isForegroundLayer {
            drawSprite(bird.currentSpriteKey(), at: CGPoint(x: Int(bird.x.rounded()), y: Int(bird.y.rounded())), in: ctx, flipX: bird.facingLeft)
        }

        // Tiny floating Z particles while cat or fox sleeps
        for z in sleepZs {
            let progress = z.age / z.maxAge
            let alpha = CGFloat(max(0.0, (1.0 - progress) * 0.9))
            drawSprite("effects/sleep_z.png", at: CGPoint(x: Int(z.x.rounded()), y: Int(z.y.rounded())), in: ctx, alpha: alpha)
        }

        // ------------------------------------------------------------------
        // LAYER 6: CONTEXTUAL AMBIENT EFFECTS
        // ------------------------------------------------------------------
        if atmos.lightGlow > 0.55 {
            for ff in fireflies.prefix(config.effects.maxFireflies) {
                let fx = ff.baseX + sin(elapsed * ff.speed + ff.phase) * 9.0
                let fy = ff.baseY + cos(elapsed * ff.speed * 1.3 + ff.phase) * 2.5
                let pulse = (sin(elapsed * 2.6 + ff.phase) + 1.0) * 0.5
                let key = pulse > 0.55 ? "effects/firefly_1.png" : "effects/firefly_0.png"
                let alpha = CGFloat(0.25 + 0.75 * pulse) * atmos.lightGlow
                drawSprite(key, at: CGPoint(x: Int(fx.rounded()), y: Int(fy.rounded())), in: ctx, alpha: alpha)
            }
        }

        for actor in dayActors {
            let f = Int(elapsed * (actor.isButterfly ? 7.0 : 2.5) + actor.phase) % 2
            let key = actor.isButterfly ? "effects/butterfly_\(f).png" : "effects/leaf_\(f).png"
            drawSprite(key, at: CGPoint(x: Int(actor.x.rounded()), y: Int(actor.y.rounded())), in: ctx)
        }

        let weatherMode = config.weather.lowercased()
        if weatherMode == "rain" || weatherMode == "snow" {
            let key = weatherMode == "rain" ? "effects/rain.png" : "effects/snow.png"
            for drop in weatherDrops {
                drawSprite(key, at: CGPoint(x: Int(drop.x.rounded()), y: Int(drop.y.rounded())), in: ctx, alpha: 0.78)
            }
        }

        ctx.restoreGState()
    }

    // MARK: - Crisp Nearest-Neighbor Sprite Drawing Helpers

    private func drawSprite(_ key: String, at origin: CGPoint, in ctx: CGContext, alpha: CGFloat = 1.0, flipX: Bool = false) {
        guard let cg = atlas[key] else { return }
        let w = CGFloat(cg.width)
        let h = CGFloat(cg.height)
        ctx.saveGState()
        ctx.setAlpha(alpha)
        if flipX {
            ctx.translateBy(x: origin.x + w, y: origin.y + h)
            ctx.scaleBy(x: -1, y: -1)
        } else {
            ctx.translateBy(x: origin.x, y: origin.y + h)
            ctx.scaleBy(x: 1, y: -1)
        }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        ctx.restoreGState()
    }

    private func drawTintedSprite(_ key: String, at origin: CGPoint, in ctx: CGContext, tint: (CGFloat, CGFloat, CGFloat), alpha: CGFloat = 1.0) {
        guard let cg = atlas[key] else { return }
        let w = CGFloat(cg.width)
        let h = CGFloat(cg.height)
        ctx.saveGState()
        ctx.setAlpha(alpha)
        ctx.translateBy(x: origin.x, y: origin.y + h)
        ctx.scaleBy(x: 1, y: -1)
        let rect = CGRect(x: 0, y: 0, width: w, height: h)
        ctx.draw(cg, in: rect)
        ctx.clip(to: rect, mask: cg)
        ctx.setBlendMode(.multiply)
        ctx.setFillColor(CGColor(srgbRed: tint.0, green: tint.1, blue: tint.2, alpha: 1.0))
        ctx.fill(rect)
        ctx.restoreGState()
    }

    private func drawTiledTintedSprite(_ key: String, y: Int, offsetX: Int, in ctx: CGContext, tint: (CGFloat, CGFloat, CGFloat)) {
        guard let cg = atlas[key] else { return }
        let tileW = cg.width
        guard tileW > 0 else { return }
        let shift = ((offsetX % tileW) + tileW) % tileW
        var drawX = -shift
        while drawX < logicalWidth {
            drawTintedSprite(key, at: CGPoint(x: drawX, y: y), in: ctx, tint: tint)
            drawX += tileW
        }
    }
}

// MARK: - MTMR Touch Bar Item Host (Finder-Excluded Empty-State Integration)

final class CozyPixelWorldBarItem: NSCustomTouchBarItem, TouchBarPreviewSource {
    let previewChanges = PreviewChanges()

    private static let excludedBundleIds: Set<String> = [
        "com.apple.finder",
        "Toxblh.MTMR",
        "com.apple.loginwindow",
        "com.apple.SecurityAgent",
        "com.apple.UserNotificationCenter",
    ]

    static func shouldShow(excluding terminated: NSRunningApplication? = nil) -> Bool {
        let cfg = CozyWorldConfig.load()
        if cfg.forceVisible == true {
            return true
        }
        let terminatedPid = terminated?.processIdentifier
        for app in NSWorkspace.shared.runningApplications {
            guard app.activationPolicy == .regular, !app.isTerminated else { continue }
            if let tPid = terminatedPid, app.processIdentifier == tPid { continue }
            guard let bid = app.bundleIdentifier, !bid.isEmpty else { continue }
            if !excludedBundleIds.contains(bid) {
                return false
            }
        }
        return true
    }

    private let worldView: CozyPixelWorldView
    private var widthConstraint: NSLayoutConstraint!
    private var isSystemAsleep: Bool = false
    private var isCurrentlyVisible: Bool = false

    override init(identifier: NSTouchBarItem.Identifier) {
        let cfg = CozyWorldConfig.load()
        let w = CGFloat(max(160, cfg.width))
        worldView = CozyPixelWorldView(frame: NSRect(x: 0, y: 0, width: w, height: 30))
        super.init(identifier: identifier)

        worldView.translatesAutoresizingMaskIntoConstraints = false
        widthConstraint = worldView.widthAnchor.constraint(equalToConstant: w)
        NSLayoutConstraint.activate([
            widthConstraint,
            worldView.heightAnchor.constraint(equalToConstant: 30),
        ])
        view = worldView

        let nc = NSWorkspace.shared.notificationCenter
        nc.addObserver(self, selector: #selector(handleWorkspaceUpdate(_:)), name: NSWorkspace.didLaunchApplicationNotification, object: nil)
        nc.addObserver(self, selector: #selector(handleWorkspaceUpdate(_:)), name: NSWorkspace.didTerminateApplicationNotification, object: nil)
        nc.addObserver(self, selector: #selector(handleWorkspaceUpdate(_:)), name: NSWorkspace.didActivateApplicationNotification, object: nil)
        nc.addObserver(self, selector: #selector(handleSleep(_:)), name: NSWorkspace.willSleepNotification, object: nil)
        nc.addObserver(self, selector: #selector(handleWake(_:)), name: NSWorkspace.didWakeNotification, object: nil)

        evaluateVisibility(animated: false)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        worldView.stopAnimating()
    }

    @objc private func handleWorkspaceUpdate(_ note: Notification) {
        evaluateVisibility(animated: true)
    }

    @objc private func handleSleep(_ note: Notification) {
        isSystemAsleep = true
        worldView.stopAnimating()
    }

    @objc private func handleWake(_ note: Notification) {
        isSystemAsleep = false
        evaluateVisibility(animated: false)
    }

    private func evaluateVisibility(animated: Bool) {
        let cfg = CozyWorldConfig.load()
        let shouldShow = Self.shouldShow()

        if shouldShow {
            let targetWidth = CGFloat(max(160, cfg.width))
            if widthConstraint.constant != targetWidth {
                widthConstraint.constant = targetWidth
            }
            if !isCurrentlyVisible {
                isCurrentlyVisible = true
                worldView.setShownInBar(true)
                if animated {
                    worldView.alphaValue = 0.0
                    NSAnimationContext.runAnimationGroup { ctx in
                        ctx.duration = 0.18
                        worldView.animator().alphaValue = 1.0
                    }
                } else {
                    worldView.alphaValue = 1.0
                }
                previewChanges.send()
            }
            if !isSystemAsleep {
                worldView.startAnimating()
            }
        } else {
            worldView.stopAnimating()
            if isCurrentlyVisible || !worldView.isHidden {
                isCurrentlyVisible = false
                worldView.setShownInBar(false)
                previewChanges.send()
            }
        }
    }
}
