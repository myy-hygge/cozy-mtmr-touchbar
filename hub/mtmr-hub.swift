import Cocoa
import Foundation

// MARK: - Config & Paths

struct HubConfig: Decodable {
    struct Modules: Decodable {
        var system: Bool = true
        var appSwitcher: Bool = true
        var activeApp: Bool = false
        var shortcuts: Bool = false
        var aiAgents: Bool = false
        var music: Bool = false
    }
    struct AppSwitcherConfig: Decodable {
        var maxVisibleApps: Int = 5
    }
    struct ProviderConfig: Decodable {
        var enabled: Bool = true
        var bundleId: String?
        var displayName: String?
    }
    struct AIAgentsConfig: Decodable {
        var completedDisplaySeconds: Double = 20
        var errorDisplaySeconds: Double = 45
        var staleActiveSeconds: Double = 600
        var providers: [String: ProviderConfig] = [:]
    }
    struct MusicConfig: Decodable {
        var showInBackground: Bool = true
        var onlyYtmRs: Bool = false
        var longTapBundleId: String? = nil
        var maxTitleLength: Int = 26
    }

    var modules: Modules = Modules()
    var appSwitcher: AppSwitcherConfig = AppSwitcherConfig()
    var aiAgents: AIAgentsConfig = AIAgentsConfig()
    var music: MusicConfig = MusicConfig()

    static func load() -> HubConfig {
        guard let data = try? Data(contentsOf: HubPaths.configFile),
              let cfg = try? JSONDecoder().decode(HubConfig.self, from: data) else {
            return HubConfig()
        }
        return cfg
    }
}

final class HubPaths {
    static let home = FileManager.default.homeDirectoryForCurrentUser
    static let base: URL = {
        if let custom = ProcessInfo.processInfo.environment["MTMR_TOUCHBAR_DIR"], !custom.isEmpty {
            return URL(fileURLWithPath: custom, isDirectory: true)
        }
        return home.appendingPathComponent(".config/mtmr-touchbar", isDirectory: true)
    }()
    static let configFile = base.appendingPathComponent("config.json")
    static let cacheDir = base.appendingPathComponent("cache", isDirectory: true)
    static let iconsDir = cacheDir.appendingPathComponent("icons", isDirectory: true)
    static let switcherIconsDir = iconsDir.appendingPathComponent("switcher", isDirectory: true)
    static let switcherDir = cacheDir.appendingPathComponent("switcher", isDirectory: true)
    static let switcherSlotsFile = switcherDir.appendingPathComponent("slots.json")
    static let switcherMoreFile = switcherDir.appendingPathComponent("more.json")
    static let switcherPageTrigger = switcherDir.appendingPathComponent(".page")
    static let agentsDir = cacheDir.appendingPathComponent("agents", isDirectory: true)
    static let activeAppCache = cacheDir.appendingPathComponent("active-app.json")
    static let aiStatusCache = cacheDir.appendingPathComponent("ai-status.json")
    static let aiCurrentCache = cacheDir.appendingPathComponent("ai-current.json")
    static let aiCycleFile = agentsDir.appendingPathComponent(".cycle")
    static let musicStatusCache = cacheDir.appendingPathComponent("music-status.json")
    static let musicCurrentCache = cacheDir.appendingPathComponent("music-current.json")

    static func switcherSlotFile(_ index: Int) -> URL {
        return switcherDir.appendingPathComponent("slot-\(index).json")
    }

    static func ensureDirectories() {
        let fm = FileManager.default
        for dir in [cacheDir, iconsDir, switcherIconsDir, switcherDir, agentsDir] {
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
    }
}

// MARK: - Atomic File Helper

func atomicWrite(_ content: String, to url: URL) {
    let dir = url.deletingLastPathComponent()
    let tmp = dir.appendingPathComponent(".\(url.lastPathComponent).tmp.\(ProcessInfo.processInfo.processIdentifier).\(UInt32.random(in: 0...99999))")
    guard let data = content.data(using: .utf8) else { return }
    do {
        try data.write(to: tmp, options: [])
        _ = rename(tmp.path, url.path)
    } catch {
        try? FileManager.default.removeItem(at: tmp)
    }
}

func encodeMTMRButton(title: String, iconFilePath: String? = nil, systemName: String? = nil) -> String {
    var payload: [String: Any] = ["title": title]
    if let path = iconFilePath {
        payload["image"] = ["filePath": path]
    } else if let sym = systemName {
        payload["image"] = ["systemName": sym]
    }
    guard let data = try? JSONSerialization.data(withJSONObject: payload, options: []),
          let str = String(data: data, encoding: .utf8) else {
        return ""
    }
    return str
}

func truncateText(_ text: String, maxChars: Int) -> String {
    guard maxChars > 1, text.count > maxChars else { return text }
    let idx = text.index(text.startIndex, offsetBy: maxChars - 1)
    return String(text[..<idx]) + "…"
}

// MARK: - Icon Cache

final class IconCache {
    static let shared = IconCache()
    private let fm = FileManager.default
    private let pixelSize = 44        // 22pt @2x Retina for standard pills
    private let switcherPixelSize = 48 // 24pt @2x Retina for dock icon + underline indicator

    func cachedPNGPath(for app: NSRunningApplication) -> String? {
        let bundleId = app.bundleIdentifier ?? sanitizeFilename(app.localizedName ?? "unknown")
        let safeId = sanitizeFilename(bundleId)
        let dest = HubPaths.iconsDir.appendingPathComponent("\(safeId).png")

        if fm.fileExists(atPath: dest.path) {
            return dest.path
        }

        let sourceImage = resolveAppIcon(for: app)
        guard let image = sourceImage, renderPNG(image: image, pixelSize: pixelSize, to: dest) else {
            return nil
        }
        return dest.path
    }

    func cachedPNGPath(forBundleId bundleId: String) -> String? {
        guard !bundleId.isEmpty else { return nil }
        let safeId = sanitizeFilename(bundleId)
        let dest = HubPaths.iconsDir.appendingPathComponent("\(safeId).png")
        if fm.fileExists(atPath: dest.path) {
            return dest.path
        }
        guard let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleId) else {
            return nil
        }
        let image = NSWorkspace.shared.icon(forFile: appURL.path)
        guard renderPNG(image: image, pixelSize: pixelSize, to: dest) else { return nil }
        return dest.path
    }

    /// Renders a 48×48 (@2x) switcher icon with identical vertical alignment in both states:
    /// - active:   100% crisp opacity + subtle native white pill underline beneath the icon.
    /// - inactive: 72% opacity, no underline (zero vertical shift when switching).
    func cachedSwitcherPNGPath(for app: NSRunningApplication, isActive: Bool) -> String? {
        let bundleId = app.bundleIdentifier ?? sanitizeFilename(app.localizedName ?? "unknown")
        let safeId = sanitizeFilename(bundleId)
        let suffix = isActive ? "active" : "inactive"
        let dest = HubPaths.switcherIconsDir.appendingPathComponent("\(safeId).\(suffix).png")

        if fm.fileExists(atPath: dest.path) {
            return dest.path
        }

        let sourceImage = resolveAppIcon(for: app)
            ?? NSImage(systemSymbolName: "macwindow", accessibilityDescription: nil)
        guard let image = sourceImage,
              renderSwitcherPNG(image: image, isActive: isActive, to: dest) else {
            return nil
        }
        return dest.path
    }

    private func resolveAppIcon(for app: NSRunningApplication) -> NSImage? {
        if let bundleURL = app.bundleURL {
            return NSWorkspace.shared.icon(forFile: bundleURL.path)
        }
        return app.icon
    }

    private func renderPNG(image: NSImage, pixelSize: Int, to url: URL) -> Bool {
        let size = NSSize(width: pixelSize, height: pixelSize)
        guard let rep = makeBitmapRep(pixelSize: pixelSize) else { return false }
        rep.size = size

        NSGraphicsContext.saveGraphicsState()
        guard let ctx = NSGraphicsContext(bitmapImageRep: rep) else {
            NSGraphicsContext.restoreGraphicsState()
            return false
        }
        NSGraphicsContext.current = ctx
        ctx.imageInterpolation = .high
        image.draw(in: NSRect(origin: .zero, size: size), from: .zero, operation: .copy, fraction: 1.0)
        ctx.flushGraphics()
        NSGraphicsContext.restoreGraphicsState()

        return writeBitmapRep(rep, to: url)
    }

    private func renderSwitcherPNG(image: NSImage, isActive: Bool, to url: URL) -> Bool {
        let px = switcherPixelSize
        guard let rep = makeBitmapRep(pixelSize: px) else { return false }
        rep.size = NSSize(width: px, height: px)

        NSGraphicsContext.saveGraphicsState()
        guard let ctx = NSGraphicsContext(bitmapImageRep: rep) else {
            NSGraphicsContext.restoreGraphicsState()
            return false
        }
        NSGraphicsContext.current = ctx
        ctx.imageInterpolation = .high

        // AppKit NSBitmapImageRep uses bottom-left origin:
        // y=9..47 (38px icon) centered horizontally (x=5..43), y=1..5 reserved for underline.
        let iconRect = NSRect(x: 5, y: 9, width: 38, height: 38)
        let alpha: CGFloat = isActive ? 1.0 : 0.72
        image.draw(in: iconRect, from: .zero, operation: .sourceOver, fraction: alpha)

        if isActive {
            // Subtle native macOS white rounded pill indicator centered beneath the icon (10pt × 2pt @2x)
            let pillRect = NSRect(x: 14, y: 1, width: 20, height: 4)
            let pillPath = NSBezierPath(roundedRect: pillRect, xRadius: 2.0, yRadius: 2.0)
            NSColor.white.withAlphaComponent(0.95).setFill()
            pillPath.fill()
        }

        ctx.flushGraphics()
        NSGraphicsContext.restoreGraphicsState()

        return writeBitmapRep(rep, to: url)
    }

    private func makeBitmapRep(pixelSize: Int) -> NSBitmapImageRep? {
        return NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pixelSize,
            pixelsHigh: pixelSize,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        )
    }

    private func writeBitmapRep(_ rep: NSBitmapImageRep, to url: URL) -> Bool {
        guard let pngData = rep.representation(using: .png, properties: [:]) else {
            return false
        }
        do {
            let tmp = url.deletingLastPathComponent().appendingPathComponent(".\(url.lastPathComponent).tmp.\(UInt32.random(in: 0...99999))")
            try pngData.write(to: tmp)
            _ = rename(tmp.path, url.path)
            return true
        } catch {
            return false
        }
    }

    private func sanitizeFilename(_ raw: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: ".-_"))
        let cleaned = raw.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" }
        let str = String(cleaned)
        return str.isEmpty ? "unknown" : str
    }
}

// MARK: - Unified Active Application & Dynamic Mini App Switcher Monitor

struct SwitcherSlotMeta: Codable {
    var slot: Int
    var bundleId: String
    var pid: Int32
    var name: String
    var active: Bool
}

final class WorkspaceAppMonitor {
    private static let excludedBundleIds: Set<String> = [
        "com.apple.finder",
        "Toxblh.MTMR",
        "com.apple.loginwindow",
        "com.apple.SecurityAgent",
        "com.apple.UserNotificationCenter",
    ]

    private static let friendlyNames: [String: String] = [
        "com.microsoft.VSCode": "VS Code",
        "com.google.Chrome": "Chrome",
        "com.google.antigravity": "Antigravity",
        "io.github.grapedjuice.ytm-rs": "ytm-rs",
        "ai.opencode.desktop": "OpenCode",
        "com.anthropic.claudefordesktop": "Claude",
        "com.googlecode.iterm2": "iTerm2",
        "com.apple.Terminal": "Terminal",
        "com.apple.finder": "Finder",
        "com.apple.Safari": "Safari",
        "com.apple.systempreferences": "Settings",
        "com.apple.ActivityMonitor": "Activity",
        "org.mozilla.firefox": "Firefox",
    ]

    private let maxHardwareSlots = 5
    private var mruOrder: [String] = []       // Most-recently-active bundle IDs first
    private var visibleWindow: [String] = []  // Stable visible page-0 slots to prevent icon jumping
    private var pageIndex: Int = 0
    private var lastPageStamp: String = ""
    private var lastActiveKey: String = ""
    private var lastSlotOutputs: [Int: String] = [:]
    private var lastMoreOutput: String?

    private var switcherDirFD: CInt = -1
    private var switcherDirSource: DispatchSourceFileSystemObject?

    func start() {
        watchSwitcherPageTrigger()
        let nc = NSWorkspace.shared.notificationCenter
        nc.addObserver(self, selector: #selector(handleActivation(_:)), name: NSWorkspace.didActivateApplicationNotification, object: nil)
        nc.addObserver(self, selector: #selector(handleLifecycleChange(_:)), name: NSWorkspace.didLaunchApplicationNotification, object: nil)
        nc.addObserver(self, selector: #selector(handleLifecycleChange(_:)), name: NSWorkspace.didTerminateApplicationNotification, object: nil)
        nc.addObserver(self, selector: #selector(handleLifecycleChange(_:)), name: NSWorkspace.didHideApplicationNotification, object: nil)
        nc.addObserver(self, selector: #selector(handleWake(_:)), name: NSWorkspace.didWakeNotification, object: nil)
        updateAll(force: true, resetPageOnExternalFocus: false)
    }

    deinit {
        switcherDirSource?.cancel()
    }

    private func watchSwitcherPageTrigger() {
        HubPaths.ensureDirectories()
        switcherDirFD = open(HubPaths.switcherDir.path, O_EVTONLY)
        guard switcherDirFD >= 0 else { return }

        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: switcherDirFD,
            eventMask: [.write, .rename, .extend],
            queue: DispatchQueue.main
        )
        source.setEventHandler { [weak self] in
            self?.checkPageTrigger()
        }
        source.setCancelHandler { [fd = switcherDirFD] in
            close(fd)
        }
        source.resume()
        switcherDirSource = source
    }

    private func checkPageTrigger() {
        guard let stamp = try? String(contentsOf: HubPaths.switcherPageTrigger, encoding: .utf8) else {
            return
        }
        let trimmed = stamp.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty && trimmed != lastPageStamp {
            lastPageStamp = trimmed
            pageIndex += 1
            updateAll(force: true, resetPageOnExternalFocus: false)
        }
    }

    @objc private func handleActivation(_ note: Notification) {
        updateAll(force: false, resetPageOnExternalFocus: true)
    }

    @objc private func handleLifecycleChange(_ note: Notification) {
        updateAll(force: false, resetPageOnExternalFocus: false)
    }

    @objc private func handleWake(_ note: Notification) {
        updateAll(force: true, resetPageOnExternalFocus: false)
    }

    func updateAll(force: Bool = false, resetPageOnExternalFocus: Bool = false) {
        updateLegacyActiveApp(force: force)
        updateAppSwitcher(force: force, resetPageOnExternalFocus: resetPageOnExternalFocus)
    }

    private func updateLegacyActiveApp(force: Bool) {
        let config = HubConfig.load()
        guard config.modules.activeApp else { return }
        guard let front = NSWorkspace.shared.frontmostApplication else { return }
        let bundleId = front.bundleIdentifier ?? ""
        let rawName = Self.friendlyNames[bundleId] ?? front.localizedName ?? "App"
        let displayName = truncateText(rawName, maxChars: 14)

        let key = "\(bundleId)|\(displayName)"
        if !force && key == lastActiveKey && FileManager.default.fileExists(atPath: HubPaths.activeAppCache.path) {
            return
        }
        lastActiveKey = key

        let pngPath = IconCache.shared.cachedPNGPath(for: front)
        let title = " \(displayName)"
        let json = pngPath != nil
            ? encodeMTMRButton(title: title, iconFilePath: pngPath)
            : encodeMTMRButton(title: title, systemName: "macwindow")
        atomicWrite(json, to: HubPaths.activeAppCache)
    }

    private func updateAppSwitcher(force: Bool, resetPageOnExternalFocus: Bool) {
        let config = HubConfig.load()
        let pageSize = max(1, min(maxHardwareSlots, config.appSwitcher.maxVisibleApps))

        let frontApp = NSWorkspace.shared.frontmostApplication
        let frontBundleId = frontApp?.bundleIdentifier ?? ""

        // 1. Collect running user-facing (.regular) apps, deduplicated by bundleIdentifier
        var runningByBundle: [String: NSRunningApplication] = [:]
        var discoveryOrder: [String] = []

        for app in NSWorkspace.shared.runningApplications {
            guard app.activationPolicy == .regular, !app.isTerminated else { continue }
            guard let bid = app.bundleIdentifier, !bid.isEmpty else { continue }
            guard !Self.excludedBundleIds.contains(bid) else { continue }
            if let existing = runningByBundle[bid] {
                if app.processIdentifier == frontApp?.processIdentifier {
                    runningByBundle[bid] = app
                } else if existing.isTerminated {
                    runningByBundle[bid] = app
                }
            } else {
                runningByBundle[bid] = app
                discoveryOrder.append(bid)
            }
        }

        // 2. Prune closed apps from MRU & stable visible window
        mruOrder = mruOrder.filter { runningByBundle[$0] != nil }
        visibleWindow = visibleWindow.filter { runningByBundle[$0] != nil }

        // Add any newly launched apps to MRU
        for bid in discoveryOrder where !mruOrder.contains(bid) {
            mruOrder.append(bid)
        }

        // Promote currently active app to top of MRU
        if !frontBundleId.isEmpty && runningByBundle[frontBundleId] != nil {
            mruOrder.removeAll { $0 == frontBundleId }
            mruOrder.insert(frontBundleId, at: 0)
        }

        // 3. Maintain a stable visible window for page 0:
        //    - If the active app is ALREADY in visibleWindow, keep its slot position stable (no flicker).
        //    - If the active app is NOT in visibleWindow (newly launched or came from overflow),
        //      promote it into visibleWindow (replacing the least-recently-used visible slot if full).
        if !frontBundleId.isEmpty && runningByBundle[frontBundleId] != nil {
            if !visibleWindow.contains(frontBundleId) {
                if visibleWindow.count < pageSize {
                    visibleWindow.insert(frontBundleId, at: 0)
                } else {
                    // Replace the least-recently-used app currently in visibleWindow
                    let lruSlot = visibleWindow.indices.max { a, b in
                        let rankA = mruOrder.firstIndex(of: visibleWindow[a]) ?? Int.max
                        let rankB = mruOrder.firstIndex(of: visibleWindow[b]) ?? Int.max
                        return rankA < rankB
                    } ?? (visibleWindow.count - 1)
                    visibleWindow[lruSlot] = frontBundleId
                }
                if resetPageOnExternalFocus {
                    pageIndex = 0
                }
            } else if resetPageOnExternalFocus && pageIndex != 0 {
                // User activated a page-0 app externally; jump back to page 0 so indicator is visible
                pageIndex = 0
            }
        }

        // Backfill open slots in visibleWindow from MRU when apps close or on initial startup
        for bid in mruOrder where visibleWindow.count < pageSize {
            if !visibleWindow.contains(bid) {
                visibleWindow.append(bid)
            }
        }

        // Full ordered list: stable page-0 window followed by overflow apps in MRU order
        let overflowApps = mruOrder.filter { !visibleWindow.contains($0) }
        let orderedBundles = visibleWindow + overflowApps

        // 4. Compute pagination cleanly
        let totalPages = max(1, Int(ceil(Double(orderedBundles.count) / Double(pageSize))))
        pageIndex = pageIndex % totalPages

        let startIdx = pageIndex * pageSize
        let endIdx = min(orderedBundles.count, startIdx + pageSize)
        let currentSlice = startIdx < endIdx ? Array(orderedBundles[startIdx..<endIdx]) : []

        // 5. Write per-slot MTMR button JSONs and metadata map
        var slotsMeta: [SwitcherSlotMeta] = []

        for slot in 0..<maxHardwareSlots {
            let slotURL = HubPaths.switcherSlotFile(slot)
            if slot < currentSlice.count, let app = runningByBundle[currentSlice[slot]] {
                let bid = currentSlice[slot]
                let isActive = (bid == frontBundleId)
                let pngPath = IconCache.shared.cachedSwitcherPNGPath(for: app, isActive: isActive)
                let out = pngPath != nil
                    ? encodeMTMRButton(title: "", iconFilePath: pngPath)
                    : encodeMTMRButton(title: "", systemName: "macwindow")

                if force || lastSlotOutputs[slot] != out {
                    lastSlotOutputs[slot] = out
                    atomicWrite(out, to: slotURL)
                }

                slotsMeta.append(SwitcherSlotMeta(
                    slot: slot,
                    bundleId: bid,
                    pid: app.processIdentifier,
                    name: Self.friendlyNames[bid] ?? app.localizedName ?? bid,
                    active: isActive
                ))
            } else {
                if force || lastSlotOutputs[slot] != "" {
                    lastSlotOutputs[slot] = ""
                    atomicWrite("", to: slotURL)
                }
            }
        }

        if let metaData = try? JSONEncoder().encode(slotsMeta),
           let metaStr = String(data: metaData, encoding: .utf8) {
            atomicWrite(metaStr, to: HubPaths.switcherSlotsFile)
        }

        // 6. Overflow button: visible ONLY when more apps are running than fit on one page
        let moreOut: String
        if orderedBundles.count > pageSize {
            let sym = (pageIndex + 1 < totalPages) ? "chevron.right" : "chevron.left"
            moreOut = encodeMTMRButton(title: "", systemName: sym)
        } else {
            moreOut = ""
        }

        if force || lastMoreOutput != moreOut {
            lastMoreOutput = moreOut
            atomicWrite(moreOut, to: HubPaths.switcherMoreFile)
        }
    }

    /// Native NSRunningApplication activation for slot tap (no duplicate instances, safe if closed)
    static func activateSlot(_ slotIndex: Int) {
        guard let data = try? Data(contentsOf: HubPaths.switcherSlotsFile),
              let slots = try? JSONDecoder().decode([SwitcherSlotMeta].self, from: data),
              let target = slots.first(where: { $0.slot == slotIndex }) else {
            return
        }

        // Prefer exact PID match, then bundleIdentifier fallback among running apps
        let running = NSWorkspace.shared.runningApplications
        let app = running.first(where: { $0.processIdentifier == target.pid && !$0.isTerminated })
            ?? running.first(where: { $0.bundleIdentifier == target.bundleId && $0.activationPolicy == .regular && !$0.isTerminated })

        guard let runningApp = app else {
            // App already terminated before tap completed — do nothing, never relaunch a closed app
            return
        }

        if runningApp.isHidden {
            runningApp.unhide()
        }
        let activated = runningApp.activate(options: .activateAllWindows)
        if !activated, let bundleURL = runningApp.bundleURL {
            // Fallback for minimized-only windows without creating a second instance
            let openCfg = NSWorkspace.OpenConfiguration()
            openCfg.activates = true
            let sem = DispatchSemaphore(value: 0)
            NSWorkspace.shared.openApplication(at: bundleURL, configuration: openCfg) { _, _ in
                sem.signal()
            }
            _ = sem.wait(timeout: .now() + 1.5)
        }
    }

    static func triggerNextPage() {
        HubPaths.ensureDirectories()
        let stamp = "\(Date().timeIntervalSince1970).\(ProcessInfo.processInfo.processIdentifier)\n"
        atomicWrite(stamp, to: HubPaths.switcherPageTrigger)
    }
}

// MARK: - AI Agent Activity Monitor

enum AgentState: String {
    case needsApproval = "NEEDS APPROVAL"
    case waitingForInput = "WAITING FOR INPUT"
    case thinking = "THINKING"
    case executing = "EXECUTING"
    case error = "ERROR"
    case completed = "COMPLETED"
    case idle = "IDLE"
    case unknown = "UNKNOWN"

    static func parse(_ raw: String) -> AgentState {
        let normalized = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased()
            .replacingOccurrences(of: "_", with: " ")
        switch normalized {
        case "NEEDS APPROVAL", "APPROVAL", "PERMISSION":
            return .needsApproval
        case "WAITING FOR INPUT", "WAITING", "INPUT":
            return .waitingForInput
        case "THINKING", "PLANNING", "RUNNING":
            return .thinking
        case "EXECUTING", "TOOL", "WORKING":
            return .executing
        case "ERROR", "FAILED":
            return .error
        case "COMPLETED", "DONE", "FINISHED":
            return .completed
        case "IDLE", "READY", "CANCELED", "CANCELLED":
            return .idle
        default:
            return .unknown
        }
    }

    var priority: Int {
        switch self {
        case .needsApproval, .waitingForInput: return 1
        case .executing, .thinking: return 2
        case .error: return 3
        case .completed: return 4
        case .unknown: return 5
        case .idle: return 99
        }
    }

    var isVisible: Bool {
        return self != .idle && self != .unknown
    }

    var shortLabel: String {
        switch self {
        case .needsApproval: return "NEEDS APPROVAL"
        case .waitingForInput: return "WAITING"
        case .thinking: return "THINKING"
        case .executing: return "EXECUTING"
        case .error: return "ERROR"
        case .completed: return "COMPLETED"
        case .idle: return "IDLE"
        case .unknown: return "UNKNOWN"
        }
    }

    var ansiColorCode: String? {
        switch self {
        case .needsApproval, .waitingForInput: return "33" // Warm amber
        case .error: return "31"                           // Muted red
        case .completed: return "32"                       // Soft green
        default: return nil                                // Crisp white
        }
    }
}

struct AgentRecord: Decodable {
    var agent: String
    var displayName: String?
    var bundleId: String?
    var state: String
    var detail: String?
    var updatedAt: Double
}

final class AIAgentMonitor {
    private var dirFD: CInt = -1
    private var dirSource: DispatchSourceFileSystemObject?
    private var expiryTimer: Timer?
    private var cycleOffset: Int = 0
    private var lastCycleStamp: String = ""
    private var lastRendered: String?

    func start() {
        watchAgentsDirectory()
        let nc = NSWorkspace.shared.notificationCenter
        nc.addObserver(self, selector: #selector(handleAppTerminated(_:)), name: NSWorkspace.didTerminateApplicationNotification, object: nil)
        nc.addObserver(self, selector: #selector(handleWake(_:)), name: NSWorkspace.didWakeNotification, object: nil)
        refresh()
    }

    deinit {
        dirSource?.cancel()
        expiryTimer?.invalidate()
    }

    private func watchAgentsDirectory() {
        HubPaths.ensureDirectories()
        dirFD = open(HubPaths.agentsDir.path, O_EVTONLY)
        guard dirFD >= 0 else { return }

        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: dirFD,
            eventMask: [.write, .rename, .delete, .extend],
            queue: DispatchQueue.main
        )
        source.setEventHandler { [weak self] in
            self?.checkCycleTrigger()
            self?.refresh()
        }
        source.setCancelHandler { [fd = dirFD] in
            close(fd)
        }
        source.resume()
        dirSource = source
    }

    private func checkCycleTrigger() {
        guard let stamp = try? String(contentsOf: HubPaths.aiCycleFile, encoding: .utf8) else {
            return
        }
        let trimmed = stamp.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty && trimmed != lastCycleStamp {
            lastCycleStamp = trimmed
            cycleOffset += 1
        }
    }

    @objc private func handleAppTerminated(_ note: Notification) {
        guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
              let termBundle = app.bundleIdentifier else {
            return
        }
        let config = HubConfig.load()
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(at: HubPaths.agentsDir, includingPropertiesForKeys: nil) else {
            return
        }
        var changed = false
        for file in files where file.pathExtension == "json" {
            guard let data = try? Data(contentsOf: file),
                  let rec = try? JSONDecoder().decode(AgentRecord.self, from: data) else {
                continue
            }
            let effectiveBundle = rec.bundleId ?? config.aiAgents.providers[rec.agent]?.bundleId ?? ""
            if effectiveBundle == termBundle {
                try? fm.removeItem(at: file)
                changed = true
            }
        }
        if changed {
            refresh()
        }
    }

    @objc private func handleWake(_ note: Notification) {
        refresh()
    }

    func refresh() {
        expiryTimer?.invalidate()
        expiryTimer = nil

        let config = HubConfig.load()
        guard config.modules.aiAgents else {
            writeEmpty()
            return
        }

        let fm = FileManager.default
        let now = Date().timeIntervalSince1970
        let files = (try? fm.contentsOfDirectory(at: HubPaths.agentsDir, includingPropertiesForKeys: nil)) ?? []

        struct ActiveEntry {
            let id: String
            let displayName: String
            let bundleId: String
            let state: AgentState
            let updatedAt: Double
        }

        var active: [ActiveEntry] = []
        var soonestExpiry: Double?

        for file in files where file.pathExtension == "json" {
            guard let data = try? Data(contentsOf: file),
                  let rec = try? JSONDecoder().decode(AgentRecord.self, from: data) else {
                continue
            }
            let providerCfg = config.aiAgents.providers[rec.agent]
            if let cfg = providerCfg, !cfg.enabled {
                continue
            }

            let state = AgentState.parse(rec.state)
            guard state.isVisible else { continue }

            let age = max(0, now - rec.updatedAt)
            let ttl: Double
            switch state {
            case .completed:
                ttl = config.aiAgents.completedDisplaySeconds
            case .error:
                ttl = config.aiAgents.errorDisplaySeconds
            default:
                ttl = config.aiAgents.staleActiveSeconds
            }

            if age >= ttl {
                continue
            }

            let exp = rec.updatedAt + ttl
            if soonestExpiry == nil || exp < soonestExpiry! {
                soonestExpiry = exp
            }

            let displayName = (rec.displayName?.isEmpty == false ? rec.displayName! : nil)
                ?? providerCfg?.displayName
                ?? rec.agent.uppercased()
            let bundleId = (rec.bundleId?.isEmpty == false ? rec.bundleId! : nil)
                ?? providerCfg?.bundleId
                ?? ""

            active.append(ActiveEntry(
                id: rec.agent,
                displayName: displayName,
                bundleId: bundleId,
                state: state,
                updatedAt: rec.updatedAt
            ))
        }

        if let nextExp = soonestExpiry {
            let delay = max(0.5, nextExp - now + 0.25)
            expiryTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
                self?.refresh()
            }
        }

        guard !active.isEmpty else {
            cycleOffset = 0
            writeEmpty()
            return
        }

        active.sort { lhs, rhs in
            if lhs.state.priority != rhs.state.priority {
                return lhs.state.priority < rhs.state.priority
            }
            return lhs.updatedAt > rhs.updatedAt
        }

        let selectedIndex = cycleOffset % active.count
        let chosen = active[selectedIndex]

        let extraSuffix = active.count > 1 ? " (+\(active.count - 1))" : ""
        let rawStateText: String
        if let ansi = chosen.state.ansiColorCode {
            rawStateText = "\u{1B}[\(ansi)m\(chosen.state.shortLabel)\u{1B}[0m"
        } else {
            rawStateText = chosen.state.shortLabel
        }
        let title = " \(chosen.displayName) | \(rawStateText)\(extraSuffix)"

        let pngPath = IconCache.shared.cachedPNGPath(forBundleId: chosen.bundleId)
        let rendered: String
        if let pngPath = pngPath {
            rendered = encodeMTMRButton(title: title, iconFilePath: pngPath)
        } else {
            rendered = encodeMTMRButton(title: title, systemName: "cpu")
        }

        if rendered != lastRendered {
            lastRendered = rendered
            atomicWrite(rendered, to: HubPaths.aiStatusCache)
        }

        let meta: [String: Any] = [
            "agent": chosen.id,
            "displayName": chosen.displayName,
            "bundleId": chosen.bundleId,
            "state": chosen.state.rawValue,
            "activeCount": active.count,
        ]
        if let metaData = try? JSONSerialization.data(withJSONObject: meta, options: []),
           let metaStr = String(data: metaData, encoding: .utf8) {
            atomicWrite(metaStr, to: HubPaths.aiCurrentCache)
        }
    }

    private func writeEmpty() {
        if lastRendered != "" {
            lastRendered = ""
            atomicWrite("", to: HubPaths.aiStatusCache)
            atomicWrite("{}", to: HubPaths.aiCurrentCache)
        }
    }
}

// MARK: - Now Playing Monitor (MediaRemote push notifications; optional ytm-rs filter)

struct MusicCurrentMeta: Codable {
    var bundleId: String
    var displayName: String
}

final class MusicMonitor {
    private static let ytmBundleId = "io.github.grapedjuice.ytm-rs"

    private typealias RegisterFn = @convention(c) (DispatchQueue) -> Void
    private typealias GetInfoFn = @convention(c) (DispatchQueue, @escaping ([String: Any]) -> Void) -> Void
    private typealias GetClientFn = @convention(c) (DispatchQueue, @escaping (AnyObject?) -> Void) -> Void
    private typealias GetClientStrFn = @convention(c) (AnyObject) -> CFString?
    private typealias GetClientPidFn = @convention(c) (AnyObject) -> Int32

    private var mrBundle: CFBundle?
    private var getInfoFn: GetInfoFn?
    private var getClientFn: GetClientFn?
    private var getBundleIdFn: GetClientStrFn?
    private var getDisplayNameFn: GetClientStrFn?
    private var getPidFn: GetClientPidFn?
    private var lastRendered: String?

    init() {
        let url = NSURL(fileURLWithPath: "/System/Library/PrivateFrameworks/MediaRemote.framework")
        guard let bundle = CFBundleCreate(kCFAllocatorDefault, url) else { return }
        mrBundle = bundle
        if let p = CFBundleGetFunctionPointerForName(bundle, "MRMediaRemoteGetNowPlayingInfo" as CFString) {
            getInfoFn = unsafeBitCast(p, to: GetInfoFn.self)
        }
        if let p = CFBundleGetFunctionPointerForName(bundle, "MRMediaRemoteGetNowPlayingClient" as CFString) {
            getClientFn = unsafeBitCast(p, to: GetClientFn.self)
        }
        if let p = CFBundleGetFunctionPointerForName(bundle, "MRNowPlayingClientGetBundleIdentifier" as CFString) {
            getBundleIdFn = unsafeBitCast(p, to: GetClientStrFn.self)
        }
        if let p = CFBundleGetFunctionPointerForName(bundle, "MRNowPlayingClientGetDisplayName" as CFString) {
            getDisplayNameFn = unsafeBitCast(p, to: GetClientStrFn.self)
        }
        if let p = CFBundleGetFunctionPointerForName(bundle, "MRNowPlayingClientGetProcessIdentifier" as CFString) {
            getPidFn = unsafeBitCast(p, to: GetClientPidFn.self)
        }
    }

    func start() {
        if let bundle = mrBundle,
           let p = CFBundleGetFunctionPointerForName(bundle, "MRMediaRemoteRegisterForNowPlayingNotifications" as CFString) {
            let register = unsafeBitCast(p, to: RegisterFn.self)
            register(DispatchQueue.main)
        }

        let dnc = NotificationCenter.default
        let names = [
            "kMRMediaRemoteNowPlayingInfoDidChangeNotification",
            "kMRMediaRemoteNowPlayingApplicationIsPlayingDidChangeNotification",
            "kMRMediaRemoteNowPlayingApplicationDidChangeNotification",
        ]
        for name in names {
            dnc.addObserver(self, selector: #selector(handleMediaNotification(_:)), name: Notification.Name(name), object: nil)
        }

        let wsnc = NSWorkspace.shared.notificationCenter
        wsnc.addObserver(self, selector: #selector(handleWorkspaceEvent(_:)), name: NSWorkspace.didActivateApplicationNotification, object: nil)
        wsnc.addObserver(self, selector: #selector(handleWorkspaceEvent(_:)), name: NSWorkspace.didTerminateApplicationNotification, object: nil)
        wsnc.addObserver(self, selector: #selector(handleWorkspaceEvent(_:)), name: NSWorkspace.didWakeNotification, object: nil)

        refresh()
    }

    @objc private func handleMediaNotification(_ note: Notification) {
        refresh()
    }

    @objc private func handleWorkspaceEvent(_ note: Notification) {
        refresh()
    }

    func refresh(completion: (() -> Void)? = nil) {
        let config = HubConfig.load()
        guard config.modules.music, let getClientFn = getClientFn, let getInfoFn = getInfoFn else {
            writeEmpty()
            completion?()
            return
        }

        getClientFn(DispatchQueue.main) { [weak self] client in
            guard let self = self else {
                completion?()
                return
            }
            guard let client = client else {
                self.writeEmpty()
                completion?()
                return
            }

            let clientBundle = (self.getBundleIdFn?(client) as String?) ?? ""
            let clientName = (self.getDisplayNameFn?(client) as String?) ?? ""
            let clientPid = self.getPidFn?(client) ?? -1

            if config.music.onlyYtmRs {
                let ytmPids = Set(NSRunningApplication.runningApplications(withBundleIdentifier: Self.ytmBundleId).map { $0.processIdentifier })
                let matchesYtm =
                    clientBundle == Self.ytmBundleId ||
                    clientName.lowercased() == "yt music" ||
                    clientName.lowercased() == "ytm-rs" ||
                    (clientPid > 0 && ytmPids.contains(clientPid))
                if !matchesYtm {
                    self.writeEmpty()
                    completion?()
                    return
                }
            }

            getInfoFn(DispatchQueue.main) { [weak self] info in
                guard let self = self else {
                    completion?()
                    return
                }
                let title = (info["kMRMediaRemoteNowPlayingInfoTitle"] as? String)?
                    .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let artist = (info["kMRMediaRemoteNowPlayingInfoArtist"] as? String)?
                    .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let rate = (info["kMRMediaRemoteNowPlayingInfoPlaybackRate"] as? Double) ?? 0.0
                let isPlaying = rate > 0.01

                guard !title.isEmpty else {
                    self.writeEmpty()
                    completion?()
                    return
                }

                let frontBundle = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? ""
                let frontIsMediaClient: Bool
                if config.music.onlyYtmRs {
                    frontIsMediaClient = (frontBundle == Self.ytmBundleId)
                } else {
                    frontIsMediaClient = (!clientBundle.isEmpty && frontBundle == clientBundle)
                        || (clientBundle.isEmpty && frontBundle == Self.ytmBundleId)
                }
                if !isPlaying && !frontIsMediaClient {
                    self.writeEmpty()
                    completion?()
                    return
                }
                if !config.music.showInBackground && !frontIsMediaClient {
                    self.writeEmpty()
                    completion?()
                    return
                }

                let combined = artist.isEmpty ? title : "\(title) — \(artist)"
                let display = " " + truncateText(combined, maxChars: config.music.maxTitleLength)
                let symbol = isPlaying ? "music.note" : "pause.fill"
                let rendered = encodeMTMRButton(title: display, systemName: symbol)

                if rendered != self.lastRendered {
                    self.lastRendered = rendered
                    atomicWrite(rendered, to: HubPaths.musicStatusCache)
                }

                let resolvedBundle = !clientBundle.isEmpty
                    ? clientBundle
                    : (config.music.onlyYtmRs ? Self.ytmBundleId : "")
                let currentMeta = MusicCurrentMeta(bundleId: resolvedBundle, displayName: clientName)
                if let metaData = try? JSONEncoder().encode(currentMeta),
                   let metaStr = String(data: metaData, encoding: .utf8) {
                    atomicWrite(metaStr, to: HubPaths.musicCurrentCache)
                }
                completion?()
            }
        }
    }

    private func writeEmpty() {
        if lastRendered != "" {
            lastRendered = ""
            atomicWrite("", to: HubPaths.musicStatusCache)
            atomicWrite("{}", to: HubPaths.musicCurrentCache)
        }
    }

    /// Opens the configured long-tap media app, or falls back to the currently active Now Playing client.
    static func openConfiguredOrCurrentMusicApp() {
        let config = HubConfig.load()
        var targetBundle = (config.music.longTapBundleId ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        if targetBundle.isEmpty,
           let data = try? Data(contentsOf: HubPaths.musicCurrentCache),
           let meta = try? JSONDecoder().decode(MusicCurrentMeta.self, from: data) {
            targetBundle = meta.bundleId.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        if targetBundle.isEmpty && config.music.onlyYtmRs {
            targetBundle = ytmBundleId
        }

        guard !targetBundle.isEmpty,
              let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: targetBundle) else {
            return
        }

        let openCfg = NSWorkspace.OpenConfiguration()
        openCfg.activates = true
        let sem = DispatchSemaphore(value: 0)
        NSWorkspace.shared.openApplication(at: appURL, configuration: openCfg) { _, _ in
            sem.signal()
        }
        _ = sem.wait(timeout: .now() + 1.5)
    }
}

// MARK: - Main Entry Point

HubPaths.ensureDirectories()

let args = CommandLine.arguments

// Fast CLI action modes (invoked by Touch Bar taps — zero daemon duplication)
if let idx = args.firstIndex(of: "--activate-slot"), idx + 1 < args.count, let slot = Int(args[idx + 1]) {
    WorkspaceAppMonitor.activateSlot(slot)
    exit(0)
}
if args.contains("--switcher-next-page") {
    WorkspaceAppMonitor.triggerNextPage()
    exit(0)
}
if args.contains("--open-music-app") {
    MusicMonitor.openConfiguredOrCurrentMusicApp()
    exit(0)
}

let workspaceMonitor = WorkspaceAppMonitor()
let aiAgentMonitor = AIAgentMonitor()
let musicMonitor = MusicMonitor()

if args.contains("--once") {
    workspaceMonitor.updateAll(force: true, resetPageOnExternalFocus: false)
    aiAgentMonitor.refresh()
    let sem = DispatchSemaphore(value: 0)
    musicMonitor.refresh { sem.signal() }
    _ = sem.wait(timeout: .now() + 2.0)
    exit(0)
}

let app = NSApplication.shared
app.setActivationPolicy(.prohibited)

workspaceMonitor.start()
aiAgentMonitor.start()
musicMonitor.start()

signal(SIGTERM) { _ in exit(0) }
signal(SIGINT) { _ in exit(0) }

RunLoop.main.run()
