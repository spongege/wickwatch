import AppKit
import CoreGraphics
import Darwin
import Foundation
import ObjectiveC.runtime

enum VirtualDisplayPreset: String, CaseIterable, Identifiable {
    case matchMain, fhd, qhd, wxga

    static let preference = "virtualDisplayPreset"
    var id: String { rawValue }

    var title: String {
        switch self {
        case .matchMain: return tr("Match main display", "匹配主屏分辨率")
        case .fhd: return "1920 × 1080 HiDPI (16:9)"
        case .qhd: return "2560 × 1440 HiDPI (16:9)"
        case .wxga: return "1440 × 900 HiDPI (16:10)"
        }
    }

    var shortTitle: String {
        switch self {
        case .matchMain: return tr("Match Main", "匹配主屏")
        case .fhd: return "1080p HiDPI"
        case .qhd: return "1440p HiDPI"
        case .wxga: return "1440×900"
        }
    }

    func logicalSize(matching main: CGSize?) -> (width: Int, height: Int, mm: CGSize) {
        switch self {
        case .matchMain:
            if let main, main.width >= 800, main.height >= 600 {
                let w = Int(main.width.rounded())
                let h = Int(main.height.rounded())
                let widthMM = Double(w) * 0.20
                let heightMM = Double(h) * 0.20
                return (w, h, CGSize(width: widthMM, height: heightMM))
            }
            return (1920, 1080, CGSize(width: 597, height: 336))
        case .fhd:
            return (1920, 1080, CGSize(width: 597, height: 336))
        case .qhd:
            return (2560, 1440, CGSize(width: 597, height: 336))
        case .wxga:
            return (1440, 900, CGSize(width: 345, height: 216))
        }
    }
}

struct DisplayInfo: Identifiable, Equatable {
    let id: CGDirectDisplayID
    let name: String
    let width: Int
    let height: Int
    let scaleFactor: CGFloat
    let isBuiltin: Bool
    let isVirtual: Bool
    let isActive: Bool
    let isDisconnectedByApp: Bool

    var resolutionLabel: String {
        guard width > 0, height > 0 else { return tr("Standby", "已断开") }
        let suffix = scaleFactor >= 2.0 ? " HiDPI" : ""
        return "\(width) × \(height)\(suffix)"
    }
}

struct DisplaySnapshot {
    let online: [CGDirectDisplayID]
    let active: [CGDirectDisplayID]
}

protocol DisplayBackend {
    var supportsSoftDisconnect: Bool { get }
    var supportsVirtualDisplay: Bool { get }
    var isBaseM3Chip: Bool { get }
    func snapshot() -> DisplaySnapshot
    func displayInfo(for id: CGDirectDisplayID, activeSet: Set<CGDirectDisplayID>,
                     virtualID: CGDirectDisplayID?, cachedName: String?,
                     disconnectedByApp: Bool) -> DisplayInfo
    func primaryPhysicalSize(excluding virtualID: CGDirectDisplayID?) -> CGSize?
    func createVirtualDisplay(width: Int, height: Int, sizeInMillimeters: CGSize) -> VirtualDisplaySession?
    func setDisplayEnabled(_ id: CGDirectDisplayID, enabled: Bool) -> Bool
    func getBrightness(_ id: CGDirectDisplayID) -> Float?
    func setBrightness(_ id: CGDirectDisplayID, value: Float) -> Bool
    func sleepDisplaysNow() async -> Bool
}

protocol VirtualDisplaySession: AnyObject {
    var displayID: CGDirectDisplayID { get }
    func invalidate()
}

// Pure Swift runtime wrapper around Apple's CoreGraphics virtual display classes.
// Uses Unmanaged<AnyObject> on alloc/init calls so ARC balances +1 ownership exactly
// and CGVirtualDisplay deallocates immediately on invalidate().
final class LiveVirtualDisplay: VirtualDisplaySession {
    static let vendorID: UInt32 = 0x5757  // "WW"
    static let productID: UInt32 = 0x0501
    private static let displayQueue = DispatchQueue(label: "io.github.spongege.wickwatch.virtualdisplay")
    private static let serialLock = NSLock()
    private static var nextSerial: UInt32 = UInt32(truncatingIfNeeded: getpid()) &* 256 &+ 1

    private var object: AnyObject?
    let displayID: CGDirectDisplayID

    static var isAvailable: Bool {
        NSClassFromString("CGVirtualDisplay") != nil &&
        NSClassFromString("CGVirtualDisplayDescriptor") != nil &&
        NSClassFromString("CGVirtualDisplaySettings") != nil &&
        NSClassFromString("CGVirtualDisplayMode") != nil
    }

    private static func allocateSerial() -> UInt32 {
        serialLock.lock()
        defer { serialLock.unlock() }
        let value = nextSerial == 0 ? 1 : nextSerial
        nextSerial = value &+ 1
        return value
    }

    // Objective-C alloc and init methods return +1 retained objects; bridge via Unmanaged to prevent leaks.
    private typealias AllocFn = @convention(c) (AnyClass, Selector) -> Unmanaged<AnyObject>?
    private typealias InitFn = @convention(c) (UnsafeMutableRawPointer, Selector) -> Unmanaged<AnyObject>?
    private typealias InitWithObjFn = @convention(c) (UnsafeMutableRawPointer, Selector, AnyObject) -> Unmanaged<AnyObject>?
    private typealias InitModeFn = @convention(c) (UnsafeMutableRawPointer, Selector, UInt, UInt, Double) -> Unmanaged<AnyObject>?
    private typealias SetObjFn = @convention(c) (AnyObject, Selector, AnyObject?) -> Void
    private typealias SetUInt32Fn = @convention(c) (AnyObject, Selector, UInt32) -> Void
    private typealias SetSizeFn = @convention(c) (AnyObject, Selector, CGSize) -> Void
    private typealias ApplySettingsFn = @convention(c) (AnyObject, Selector, AnyObject) -> ObjCBool
    private typealias GetUInt32Fn = @convention(c) (AnyObject, Selector) -> UInt32

    private static func allocate(_ className: String) -> (AnyClass, Unmanaged<AnyObject>)? {
        guard let cls: AnyClass = NSClassFromString(className) else { return nil }
        let allocSel = NSSelectorFromString("alloc")
        guard let method = class_getClassMethod(cls, allocSel) else { return nil }
        let fn = unsafeBitCast(method_getImplementation(method), to: AllocFn.self)
        guard let raw = fn(cls, allocSel) else { return nil }
        return (cls, raw)
    }

    private static func initPlain(_ className: String) -> AnyObject? {
        guard let (cls, raw) = allocate(className) else { return nil }
        let sel = NSSelectorFromString("init")
        guard let method = class_getInstanceMethod(cls, sel) else {
            raw.release()
            return nil
        }
        let fn = unsafeBitCast(method_getImplementation(method), to: InitFn.self)
        return fn(raw.toOpaque(), sel)?.takeRetainedValue()
    }

    private static func callSetObject(_ target: AnyObject, _ selectorName: String, _ value: AnyObject?) {
        let sel = NSSelectorFromString(selectorName)
        guard let cls = object_getClass(target), let method = class_getInstanceMethod(cls, sel) else { return }
        let fn = unsafeBitCast(method_getImplementation(method), to: SetObjFn.self)
        fn(target, sel, value)
    }

    private static func callSetUInt32(_ target: AnyObject, _ selectorName: String, _ value: UInt32) {
        let sel = NSSelectorFromString(selectorName)
        guard let cls = object_getClass(target), let method = class_getInstanceMethod(cls, sel) else { return }
        let fn = unsafeBitCast(method_getImplementation(method), to: SetUInt32Fn.self)
        fn(target, sel, value)
    }

    private static func callSetSize(_ target: AnyObject, _ selectorName: String, _ value: CGSize) {
        let sel = NSSelectorFromString(selectorName)
        guard let cls = object_getClass(target), let method = class_getInstanceMethod(cls, sel) else { return }
        let fn = unsafeBitCast(method_getImplementation(method), to: SetSizeFn.self)
        fn(target, sel, value)
    }

    private static func makeMode(width: Int, height: Int, refreshRate: Double = 60) -> AnyObject? {
        guard let (cls, raw) = allocate("CGVirtualDisplayMode") else { return nil }
        let sel = NSSelectorFromString("initWithWidth:height:refreshRate:")
        guard let method = class_getInstanceMethod(cls, sel) else {
            raw.release()
            return nil
        }
        let fn = unsafeBitCast(method_getImplementation(method), to: InitModeFn.self)
        return fn(raw.toOpaque(), sel, UInt(width), UInt(height), refreshRate)?.takeRetainedValue()
    }

    init?(width: Int, height: Int, sizeInMillimeters: CGSize) {
        let created: (AnyObject, CGDirectDisplayID)? = autoreleasepool {
            guard width >= 640, height >= 480,
                  let descriptor = Self.initPlain("CGVirtualDisplayDescriptor") else { return nil }

            let backingWidth = UInt32(min(7680, width * 2))
            let backingHeight = UInt32(min(4320, height * 2))
            let serial = Self.allocateSerial()
            Self.callSetObject(descriptor, "setName:", "Wickwatch Virtual Display" as NSString)
            Self.callSetUInt32(descriptor, "setMaxPixelsWide:", backingWidth)
            Self.callSetUInt32(descriptor, "setMaxPixelsHigh:", backingHeight)
            Self.callSetSize(descriptor, "setSizeInMillimeters:", sizeInMillimeters)
            Self.callSetUInt32(descriptor, "setVendorID:", Self.vendorID)
            Self.callSetUInt32(descriptor, "setProductID:", Self.productID)
            Self.callSetUInt32(descriptor, "setSerialNum:", serial)
            if let cls = object_getClass(descriptor),
               class_getInstanceMethod(cls, NSSelectorFromString("setDispatchQueue:")) != nil {
                Self.callSetObject(descriptor, "setDispatchQueue:", Self.displayQueue)
            } else {
                Self.callSetObject(descriptor, "setQueue:", Self.displayQueue)
            }

            guard let (displayCls, rawDisplay) = Self.allocate("CGVirtualDisplay") else { return nil }
            let initSel = NSSelectorFromString("initWithDescriptor:")
            guard let initMethod = class_getInstanceMethod(displayCls, initSel) else {
                rawDisplay.release()
                return nil
            }
            let initFn = unsafeBitCast(method_getImplementation(initMethod), to: InitWithObjFn.self)
            guard let display = initFn(rawDisplay.toOpaque(), initSel, descriptor)?.takeRetainedValue() else { return nil }

            guard let settings = Self.initPlain("CGVirtualDisplaySettings") else { return nil }
            Self.callSetUInt32(settings, "setHiDPI:", 1)

            var modeSpecs: [(Int, Int)] = [(width, height)]
            for fallback in [(1920, 1080), (2560, 1440), (1680, 1050), (1440, 900), (1280, 720)] {
                if !modeSpecs.contains(where: { $0.0 == fallback.0 && $0.1 == fallback.1 }),
                   fallback.0 * 2 <= Int(backingWidth), fallback.1 * 2 <= Int(backingHeight) {
                    modeSpecs.append(fallback)
                }
            }
            let modes = modeSpecs.compactMap { Self.makeMode(width: $0.0, height: $0.1) }
            guard !modes.isEmpty else { return nil }
            Self.callSetObject(settings, "setModes:", modes as NSArray)

            let applySel = NSSelectorFromString("applySettings:")
            guard let applyMethod = class_getInstanceMethod(displayCls, applySel) else { return nil }
            let applyFn = unsafeBitCast(method_getImplementation(applyMethod), to: ApplySettingsFn.self)
            guard applyFn(display, applySel, settings).boolValue else { return nil }

            let idSel = NSSelectorFromString("displayID")
            guard let idMethod = class_getInstanceMethod(displayCls, idSel) else { return nil }
            let idFn = unsafeBitCast(method_getImplementation(idMethod), to: GetUInt32Fn.self)
            let id = idFn(display, idSel)
            guard id != 0, id != kCGNullDirectDisplay else { return nil }
            return (display, id)
        }
        guard let (display, id) = created else { return nil }
        self.object = display
        self.displayID = id
    }

    func invalidate() {
        autoreleasepool {
            object = nil
        }
    }

    deinit {
        autoreleasepool {
            object = nil
        }
    }
}

final class MacDisplayBackend: DisplayBackend {
    static let shared = MacDisplayBackend()

    private typealias ConfigureDisplayEnabledFn = @convention(c) (CGDisplayConfigRef?, CGDirectDisplayID, Bool) -> CGError
    private typealias CanChangeBrightnessFn = @convention(c) (CGDirectDisplayID) -> Bool
    private typealias GetBrightnessFn = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias SetBrightnessFn = @convention(c) (CGDirectDisplayID, Float) -> Int32

    private var loadedSymbols = false
    private var configureDisplayEnabled: ConfigureDisplayEnabledFn?
    private var canChangeBrightness: CanChangeBrightnessFn?
    private var getBrightnessFn: GetBrightnessFn?
    private var setBrightnessFn: SetBrightnessFn?

    private func loadSymbolsIfNeeded() {
        guard !loadedSymbols else { return }
        loadedSymbols = true

        for path in [
            "/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics",
            "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight",
        ] {
            guard let handle = dlopen(path, RTLD_LAZY) else { continue }
            if let sym = dlsym(handle, "CGSConfigureDisplayEnabled") ?? dlsym(handle, "SLSConfigureDisplayEnabled") {
                configureDisplayEnabled = unsafeBitCast(sym, to: ConfigureDisplayEnabledFn.self)
                break
            }
        }

        if let handle = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY) {
            if let sym = dlsym(handle, "DisplayServicesCanChangeBrightness") {
                canChangeBrightness = unsafeBitCast(sym, to: CanChangeBrightnessFn.self)
            }
            if let sym = dlsym(handle, "DisplayServicesGetBrightness") {
                getBrightnessFn = unsafeBitCast(sym, to: GetBrightnessFn.self)
            }
            if let sym = dlsym(handle, "DisplayServicesSetBrightness") {
                setBrightnessFn = unsafeBitCast(sym, to: SetBrightnessFn.self)
            }
        }
    }

    var supportsSoftDisconnect: Bool {
        loadSymbolsIfNeeded()
        return configureDisplayEnabled != nil
    }

    var supportsVirtualDisplay: Bool {
        LiveVirtualDisplay.isAvailable
    }

    lazy var isBaseM3Chip: Bool = {
        var size = 0
        guard sysctlbyname("machdep.cpu.brand_string", nil, &size, nil, 0) == 0, size > 0 else { return false }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname("machdep.cpu.brand_string", &buffer, &size, nil, 0) == 0 else { return false }
        let brand = String(cString: buffer).trimmingCharacters(in: .whitespacesAndNewlines)
        // Only the base Apple M3 (not M3 Pro / Max / Ultra) has known built-in reconnect caveats.
        return brand == "Apple M3"
    }()

    func snapshot() -> DisplaySnapshot {
        var onlineCount: UInt32 = 0
        var online = [CGDirectDisplayID](repeating: 0, count: 16)
        let onlineStatus = CGGetOnlineDisplayList(UInt32(online.count), &online, &onlineCount)
        let onlineIDs = onlineStatus == .success ? Array(online.prefix(Int(onlineCount))) : []

        var activeCount: UInt32 = 0
        var active = [CGDirectDisplayID](repeating: 0, count: 16)
        let activeStatus = CGGetActiveDisplayList(UInt32(active.count), &active, &activeCount)
        let activeIDs = activeStatus == .success ? Array(active.prefix(Int(activeCount))) : []

        return DisplaySnapshot(online: onlineIDs, active: activeIDs)
    }

    func displayInfo(for id: CGDirectDisplayID, activeSet: Set<CGDirectDisplayID>,
                     virtualID: CGDirectDisplayID?, cachedName: String?,
                     disconnectedByApp: Bool) -> DisplayInfo {
        let screen = NSScreen.screens.first {
            ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == id
        }
        let isVirtual = id == virtualID ||
            (CGDisplayVendorNumber(id) == LiveVirtualDisplay.vendorID &&
             CGDisplayModelNumber(id) == LiveVirtualDisplay.productID)
        let isBuiltin = !isVirtual && CGDisplayIsBuiltin(id) != 0
        let defaultName: String
        if isVirtual {
            defaultName = tr("Wickwatch Virtual Display", "Wickwatch 虚拟隐私屏")
        } else if isBuiltin {
            defaultName = tr("Built-in Display", "内建显示器")
        } else {
            defaultName = tr("External Display", "外接显示器") + " #\(id)"
        }
        let name = screen?.localizedName ?? cachedName ?? defaultName
        let width: Int
        let height: Int
        let scale: CGFloat
        if let screen {
            width = Int(screen.frame.width.rounded())
            height = Int(screen.frame.height.rounded())
            scale = screen.backingScaleFactor
        } else if activeSet.contains(id) {
            width = CGDisplayPixelsWide(id)
            height = CGDisplayPixelsHigh(id)
            scale = 1.0
        } else {
            width = 0
            height = 0
            scale = 1.0
        }
        return DisplayInfo(
            id: id,
            name: name,
            width: width,
            height: height,
            scaleFactor: scale,
            isBuiltin: isBuiltin,
            isVirtual: isVirtual,
            isActive: activeSet.contains(id),
            isDisconnectedByApp: disconnectedByApp
        )
    }

    func primaryPhysicalSize(excluding virtualID: CGDirectDisplayID?) -> CGSize? {
        for screen in NSScreen.screens {
            guard let id = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value,
                  id != virtualID else { continue }
            return screen.frame.size
        }
        return nil
    }

    func createVirtualDisplay(width: Int, height: Int, sizeInMillimeters: CGSize) -> VirtualDisplaySession? {
        LiveVirtualDisplay(width: width, height: height, sizeInMillimeters: sizeInMillimeters)
    }

    func setDisplayEnabled(_ id: CGDirectDisplayID, enabled: Bool) -> Bool {
        loadSymbolsIfNeeded()
        guard let fn = configureDisplayEnabled else { return false }
        var config: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&config) == .success, let config else { return false }
        let status = fn(config, id, enabled)
        guard status == .success else {
            CGCancelDisplayConfiguration(config)
            return false
        }
        return CGCompleteDisplayConfiguration(config, .forSession) == .success
    }

    func getBrightness(_ id: CGDirectDisplayID) -> Float? {
        loadSymbolsIfNeeded()
        guard let canChange = canChangeBrightness, canChange(id), let get = getBrightnessFn else { return nil }
        var value: Float = 0
        guard get(id, &value) == 0, value.isFinite else { return nil }
        return max(0, min(1, value))
    }

    func setBrightness(_ id: CGDirectDisplayID, value: Float) -> Bool {
        loadSymbolsIfNeeded()
        guard let canChange = canChangeBrightness, canChange(id), let set = setBrightnessFn else { return false }
        return set(id, max(0, min(1, value))) == 0
    }

    // Use Apple's pmset displaysleepnow (SLSDisplayManagerRequestDisplaysIdle) because legacy
    // IODisplayWrangler IORequestIdle is a no-op on Apple Silicon when the wrangler state is 0.
    func sleepDisplaysNow() async -> Bool {
        await Task.detached(priority: .userInitiated) {
            let task = Process()
            task.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
            task.arguments = ["displaysleepnow"]
            task.standardOutput = FileHandle.nullDevice
            task.standardError = FileHandle.nullDevice
            do {
                try task.run()
                task.waitUntilExit()
                return task.terminationStatus == 0
            } catch {
                return false
            }
        }.value
    }
}

@MainActor
final class DisplayController: ObservableObject {
    private enum Key {
        static let disconnectedIDs = "displayControl.disconnectedIDs"
        static let savedBrightness = "displayControl.savedBrightness"
        static let restoreOnSessionEnd = "displayControl.restoreOnSessionEnd"
        static let restoreOnWake = "displayControl.restoreOnWake"
        static let restoreOnLock = "displayControl.restoreOnLock"
    }

    let prefs: UserDefaults
    private let backend: DisplayBackend
    private let lockNotificationCenter: NotificationCenter
    private let confirmDisconnect: ConfirmDisconnect
    private var disconnectTask: Task<Bool, Never>?
    private var requestID: UUID?
    private var expectedPhysicalIDs: Set<CGDirectDisplayID>?
    private var screenLocked = false
    private var sleepObserver: NSObjectProtocol?
    private let virtualReadyAttempts: Int
    private let virtualPollMillis: Int
    private var virtualDisplay: VirtualDisplaySession?
    private var virtualDisplayForPrivacy = false
    private var disconnectedIDs = Set<CGDirectDisplayID>()
    private var cachedNames = [CGDirectDisplayID: String]()
    private var savedBrightness = [CGDirectDisplayID: Float]()
    private var wakeObserver: NSObjectProtocol?
    private var screenObserver: NSObjectProtocol?
    private var lockObserver: NSObjectProtocol?
    private var unlockObserver: NSObjectProtocol?

    @Published private(set) var displays = [DisplayInfo]()
    @Published private(set) var privacyActive = false
    @Published private(set) var standaloneVirtualActive = false
    @Published private(set) var disconnectSeconds: Int?
    var onCountdownChanged: ((Int?) -> Void)?
    @Published private(set) var isTransitioning = false
    @Published private(set) var statusMessage = ""
    @Published private(set) var errorMessage = ""

    @Published var virtualPreset: VirtualDisplayPreset {
        didSet {
            guard virtualPreset != oldValue else { return }
            prefs.set(virtualPreset.rawValue, forKey: VirtualDisplayPreset.preference)
        }
    }

    @Published var restoreOnSessionEnd: Bool {
        didSet { prefs.set(restoreOnSessionEnd, forKey: Key.restoreOnSessionEnd) }
    }

    @Published var restoreOnWake: Bool {
        didSet { prefs.set(restoreOnWake, forKey: Key.restoreOnWake) }
    }

    @Published var restoreOnLock: Bool {
        didSet { prefs.set(restoreOnLock, forKey: Key.restoreOnLock) }
    }

    var onStateChanged: (() -> Void)?

    var supportsPhysicalDisconnect: Bool { backend.supportsSoftDisconnect }
    var supportsVirtualDisplay: Bool { backend.supportsVirtualDisplay }
    var isBaseM3Chip: Bool { backend.isBaseM3Chip }
    var hasDisconnectedDisplays: Bool { !disconnectedIDs.isEmpty }
    var virtualDisplayID: CGDirectDisplayID? { virtualDisplay?.displayID }

    init(prefs: UserDefaults = .standard, backend: DisplayBackend = MacDisplayBackend.shared,
         lockNotificationCenter: NotificationCenter = DistributedNotificationCenter.default(),
         virtualReadyAttempts: Int = 50, virtualPollMillis: Int = 40,
         confirmDisconnect: @escaping ConfirmDisconnect = { theme, target, tick, cancel in
             await DisconnectConfirmation.show(theme: theme, target: target, tick: tick, cancel: cancel)
         }) {
        self.prefs = prefs
        self.backend = backend
        self.confirmDisconnect = confirmDisconnect
        self.lockNotificationCenter = lockNotificationCenter
        self.virtualReadyAttempts = max(1, virtualReadyAttempts)
        self.virtualPollMillis = max(0, virtualPollMillis)
        virtualPreset = VirtualDisplayPreset(rawValue: prefs.string(forKey: VirtualDisplayPreset.preference) ?? "") ?? .matchMain
        restoreOnSessionEnd = (prefs.object(forKey: Key.restoreOnSessionEnd) as? Bool) ?? true
        restoreOnWake = (prefs.object(forKey: Key.restoreOnWake) as? Bool) ?? true
        restoreOnLock = (prefs.object(forKey: Key.restoreOnLock) as? Bool) ?? true
        loadPersistedRecoveryState()
        refreshDisplays()
    }

    func start() {
        // Recover any physical displays stranded by an abrupt kill or crash on a previous run.
        if !disconnectedIDs.isEmpty {
            _ = restoreAllPhysicalDisplays(silent: true)
        }
        if sleepObserver == nil {
            sleepObserver = NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.willSleepNotification, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.cancelPendingDisconnect() }
            }
        }
        if wakeObserver == nil {
            wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.cancelPendingDisconnect()
                    if self.restoreOnWake && !self.disconnectedIDs.isEmpty {
                        _ = self.restoreAllPhysicalDisplays()
                    } else {
                        self.refreshDisplays()
                    }
                }
            }
        }
        if screenObserver == nil {
            screenObserver = NotificationCenter.default.addObserver(
                forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.refreshDisplays() }
            }
        }
        // Observe loginwindow. The system Lock Screen command works on keyboards with or without Touch ID.
        if lockObserver == nil {
            lockObserver = lockNotificationCenter.addObserver(
                forName: Notification.Name("com.apple.screenIsLocked"), object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.handleScreenLockEvent(locked: true) }
            }
        }
        if unlockObserver == nil {
            unlockObserver = lockNotificationCenter.addObserver(
                forName: Notification.Name("com.apple.screenIsUnlocked"), object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.handleScreenLockEvent(locked: false) }
            }
        }
        refreshDisplays()
    }

    func stop() {
        if let sleepObserver { NSWorkspace.shared.notificationCenter.removeObserver(sleepObserver) }
        sleepObserver = nil
        if let wakeObserver { NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver) }
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
        if let lockObserver { lockNotificationCenter.removeObserver(lockObserver) }
        if let unlockObserver { lockNotificationCenter.removeObserver(unlockObserver) }
        wakeObserver = nil
        screenObserver = nil
        lockObserver = nil
        unlockObserver = nil
        restoreAllSync()
    }

    func handleScreenLockEvent(locked: Bool) {
        screenLocked = locked
        cancelPendingDisconnect()
        guard restoreOnLock, !disconnectedIDs.isEmpty else { return }
        if restoreAllPhysicalDisplays() {
            statusMessage = tr("Physical display restored by macOS screen lock.", "物理屏已随系统锁屏恢复。")
        }
    }

    /// Synchronous cleanup safe for applicationWillTerminate.
    func restoreAllSync() {
        cancelPendingDisconnect()
        for id in Array(disconnectedIDs) where backend.setDisplayEnabled(id, enabled: true) {
            disconnectedIDs.remove(id)
            if let saved = savedBrightness.removeValue(forKey: id) {
                _ = backend.setBrightness(id, value: saved)
            }
        }
        persistRecoveryState()
        // Keep the recovery record and virtual fallback if a physical reconnection failed.
        guard disconnectedIDs.isEmpty else { return }
        virtualDisplay?.invalidate()
        virtualDisplay = nil
        virtualDisplayForPrivacy = false
        privacyActive = false
        standaloneVirtualActive = false
    }

    func handleSessionEnded() {
        guard restoreOnSessionEnd else { return }
        cancelPendingDisconnect()
        guard !disconnectedIDs.isEmpty else { return }
        _ = restoreAllPhysicalDisplays()
        statusMessage = tr("Physical display restored after session ended.", "守候结束，已自动恢复物理显示器。")
    }

    func refreshDisplays() {
        let snap = backend.snapshot()
        let activeSet = Set(snap.active)
        var allIDs = snap.online
        for id in snap.active where !allIDs.contains(id) { allIDs.append(id) }
        for id in disconnectedIDs where !allIDs.contains(id) { allIDs.append(id) }

        var list = [DisplayInfo]()
        for id in allIDs {
            let info = backend.displayInfo(
                for: id,
                activeSet: activeSet,
                virtualID: virtualDisplay?.displayID,
                cachedName: cachedNames[id],
                disconnectedByApp: disconnectedIDs.contains(id)
            )
            if info.isActive { cachedNames[id] = info.name }
            list.append(info)
        }
        // Built-in first, then external physical displays, then virtual displays.
        list.sort { lhs, rhs in
            let lRank = lhs.isVirtual ? 2 : (lhs.isBuiltin ? 0 : 1)
            let rRank = rhs.isVirtual ? 2 : (rhs.isBuiltin ? 0 : 1)
            return (lRank, lhs.id) < (rRank, rhs.id)
        }
        if displays != list { displays = list }
        if let expectedPhysicalIDs, expectedPhysicalIDs != Set(list.filter { $0.isActive && !$0.isVirtual }.map(\.id)) {
            cancelPendingDisconnect()
        }
        let nextPrivacy = !disconnectedIDs.isEmpty && virtualDisplay != nil && virtualDisplayForPrivacy
        if privacyActive != nextPrivacy { privacyActive = nextPrivacy }
    }

    func togglePrivacyBlackout() {
        if requestID != nil {
            cancelPendingDisconnect()
        } else if hasDisconnectedDisplays {
            _ = restoreAllPhysicalDisplays()
        } else {
            _ = beginDisconnect(only: nil)
        }
    }

    func cancelPendingDisconnect() {
        guard requestID != nil else { return }
        requestID = nil
        expectedPhysicalIDs = nil
        disconnectTask?.cancel()
        disconnectTask = nil
        statusMessage = tr("Display disconnection cancelled.", "已取消断开物理屏。")
        setCountdown(nil)
    }

    private func setCountdown(_ seconds: Int?) {
        guard disconnectSeconds != seconds else { return }
        disconnectSeconds = seconds
        onCountdownChanged?(seconds)
    }

    /// A nil target transfers every active physical display to the privacy screen.
    private func beginDisconnect(only id: CGDirectDisplayID?) -> Task<Bool, Never>? {
        guard !screenLocked, requestID == nil, !isTransitioning else { return nil }
        errorMessage = ""
        statusMessage = ""
        refreshDisplays()
        let physical = displays.filter { $0.isActive && !$0.isVirtual }
        guard supportsPhysicalDisconnect, !physical.isEmpty else {
            errorMessage = tr("No physical display can be disconnected.", "没有可断开的物理显示器。")
            return nil
        }
        let label: String
        if let id {
            guard let target = physical.first(where: { $0.id == id }),
                  displays.contains(where: { $0.id != id && $0.isActive }) else {
                errorMessage = tr("Use Privacy Blackout for the only active display.", "仅有一块活跃屏幕时，请使用虚拟隐私屏。")
                return nil
            }
            label = target.name
        } else {
            guard supportsVirtualDisplay, !hasDisconnectedDisplays else { return nil }
            label = physical.map(\.name).joined(separator: " · ")
        }
        let token = UUID()
        requestID = token
        expectedPhysicalIDs = Set(physical.map(\.id))
        let task = Task { @MainActor [weak self] () -> Bool in
            guard let self, self.requestID == token else { return false }
            defer {
                if self.requestID == token {
                    self.requestID = nil
                    self.expectedPhysicalIDs = nil
                    self.disconnectTask = nil
                    self.setCountdown(nil)
                }
            }
            let confirmed = await self.confirmDisconnect(WickwatchTheme.load(from: self.prefs), label, { [weak self] seconds in
                guard let self, self.requestID == token else { return }
                self.setCountdown(seconds)
            }, { [weak self] in
                guard let self, self.requestID == token else { return }
                self.cancelPendingDisconnect()
            })
            self.refreshDisplays()
            guard self.requestID == token, !Task.isCancelled else { return false }
            guard confirmed else {
                self.statusMessage = tr("Display disconnection cancelled.", "已取消断开物理屏。")
                return false
            }
            self.expectedPhysicalIDs = nil
            self.setCountdown(nil)
            if let id { return self.applyPhysicalDisplay(id, connected: false) }
            return await self.applyPrivacyBlackout()
        }
        disconnectTask = task
        return task
    }

    @discardableResult
    func enablePrivacyBlackout() async -> Bool {
        guard let operation = beginDisconnect(only: nil) else { return false }
        return await operation.value
    }

    /// Only reached after the confirmation window accepted the request.
    private func applyPrivacyBlackout() async -> Bool {
        isTransitioning = true
        defer { isTransitioning = false }
        guard backend.supportsSoftDisconnect else {
            errorMessage = tr("Physical display disconnection is not available on this macOS build.",
                              "当前 macOS 版本不支持物理屏软断开。")
            return false
        }
        guard backend.supportsVirtualDisplay else {
            errorMessage = tr("Virtual display creation is not available on this macOS build.",
                              "当前 macOS 版本不支持创建虚拟显示器。")
            return false
        }

        refreshDisplays()
        let physicalTargets = displays.filter { !$0.isVirtual && $0.isActive }.map(\.id)
        guard !physicalTargets.isEmpty else {
            errorMessage = tr("No active physical display to disconnect.", "没有可断开的活跃物理显示器。")
            return false
        }

        let createdHere: Bool
        if virtualDisplay == nil {
            let mainSize = backend.primaryPhysicalSize(excluding: nil)
            let spec = virtualPreset.logicalSize(matching: mainSize)
            guard let session = backend.createVirtualDisplay(width: spec.width, height: spec.height,
                                                             sizeInMillimeters: spec.mm) else {
                errorMessage = tr("Could not create the virtual display. Physical displays were left untouched.",
                                  "无法创建虚拟显示器，物理屏保持原状。")
                return false
            }
            virtualDisplay = session
            virtualDisplayForPrivacy = true
            createdHere = true
        } else {
            virtualDisplayForPrivacy = true
            createdHere = false
        }

        // Yield the main RunLoop asynchronously so WindowServer activates the virtual display quickly.
        let virtualID = virtualDisplay!.displayID
        var virtualOnline = false
        for attempt in 0..<virtualReadyAttempts {
            if Task.isCancelled { break }
            let snap = backend.snapshot()
            if snap.active.contains(virtualID) {
                virtualOnline = true
                break
            }
            if attempt + 1 < virtualReadyAttempts, virtualPollMillis > 0 {
                try? await Task.sleep(for: .milliseconds(virtualPollMillis))
            }
        }
        refreshDisplays()
        let currentTargets = displays.filter { $0.isActive && !$0.isVirtual }.map(\.id)
        guard !Task.isCancelled, !screenLocked, virtualOnline,
              displays.contains(where: { $0.id == virtualID && $0.isActive }),
              Set(physicalTargets) == Set(currentTargets) else {
            if virtualDisplay?.displayID == virtualID { virtualDisplayForPrivacy = false }
            if createdHere && virtualDisplay?.displayID == virtualID {
                virtualDisplay?.invalidate()
                virtualDisplay = nil
                virtualDisplayForPrivacy = false
            }
            if !Task.isCancelled {
                errorMessage = tr("Display configuration changed or the virtual display was unavailable.",
                                  "显示配置已改变或虚拟屏尚未就绪，已中止断屏。")
            }
            refreshDisplays()
            return false
        }

        var disconnectedCount = 0
        for id in physicalTargets {
            if let currentBrightness = backend.getBrightness(id) {
                savedBrightness[id] = currentBrightness
                // Lower backlight as an extra safeguard on hardware where standby leaves glow.
                _ = backend.setBrightness(id, value: 0)
            }
            if backend.setDisplayEnabled(id, enabled: false) {
                disconnectedIDs.insert(id)
                disconnectedCount += 1
            } else if let prior = savedBrightness.removeValue(forKey: id) {
                _ = backend.setBrightness(id, value: prior)
            }
        }

        guard disconnectedCount == physicalTargets.count else {
            let restored = restoreAllPhysicalDisplays(silent: true)
            errorMessage = restored
                ? tr("A physical display stayed on. The disconnection was cancelled.", "有物理屏未能断开，已取消本次操作。")
                : tr("Some physical displays could not be restored. Try Restore physical displays.", "部分物理屏未能恢复，请点「恢复物理显示器」。")
            return false
        }

        persistRecoveryState()
        privacyActive = true
        statusMessage = tr("Physical screen disconnected. Virtual HiDPI display is active.",
                           "物理屏已断开，虚拟 HiDPI 屏正在接管桌面。")
        refreshDisplays()
        onStateChanged?()
        return true
    }

    @discardableResult
    func restoreAllPhysicalDisplays(silent: Bool = false) -> Bool {
        cancelPendingDisconnect()
        errorMessage = ""
        let targets = Array(disconnectedIDs)
        var allSucceeded = true
        for id in targets {
            let ok = backend.setDisplayEnabled(id, enabled: true)
            if ok {
                disconnectedIDs.remove(id)
                if let prior = savedBrightness.removeValue(forKey: id) {
                    // Apply after brief settle and once more after loginwindow/lockscreen transitions.
                    for delay in [0.18, 0.65] {
                        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                            guard let self, !self.disconnectedIDs.contains(id) else { return }
                            _ = self.backend.setBrightness(id, value: prior)
                        }
                    }
                }
            } else {
                allSucceeded = false
            }
        }
        persistRecoveryState()

        if disconnectedIDs.isEmpty {
            privacyActive = false
            if virtualDisplayForPrivacy && !standaloneVirtualActive {
                virtualDisplay?.invalidate()
                virtualDisplay = nil
            }
            virtualDisplayForPrivacy = false
            if !silent && !targets.isEmpty {
                statusMessage = tr("Physical display reconnected.", "物理显示器已恢复连接。")
            }
        } else if !silent {
            errorMessage = tr("Some displays could not be reconnected automatically.",
                              "部分显示器未能自动重连，请重试或重启。")
        }
        refreshDisplays()
        onStateChanged?()
        return allSucceeded
    }

    /// Soft-disconnect or reconnect one specific physical display when at least one other active display remains.
    @discardableResult
    func setPhysicalDisplay(_ id: CGDirectDisplayID, connected: Bool) async -> Bool {
        if connected {
            cancelPendingDisconnect()
            return applyPhysicalDisplay(id, connected: true)
        }
        guard let operation = beginDisconnect(only: id) else { return false }
        return await operation.value
    }

    private func applyPhysicalDisplay(_ id: CGDirectDisplayID, connected: Bool) -> Bool {
        errorMessage = ""
        statusMessage = ""
        if connected {
            guard backend.setDisplayEnabled(id, enabled: true) else {
                errorMessage = tr("Could not reconnect display #\(id).", "无法重新连接显示器 #\(id)。")
                return false
            }
            disconnectedIDs.remove(id)
            if let prior = savedBrightness.removeValue(forKey: id) {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { [weak self] in
                    guard let self, !self.disconnectedIDs.contains(id) else { return }
                    _ = self.backend.setBrightness(id, value: prior)
                }
            }
            persistRecoveryState()
            if disconnectedIDs.isEmpty && virtualDisplayForPrivacy && !standaloneVirtualActive {
                virtualDisplay?.invalidate()
                virtualDisplay = nil
                virtualDisplayForPrivacy = false
                privacyActive = false
            }
            statusMessage = tr("Display reconnected.", "显示器已重新连接。")
            refreshDisplays()
            onStateChanged?()
            return true
        } else {
            guard backend.supportsSoftDisconnect else {
                errorMessage = tr("Physical display disconnection is not available on this macOS build.",
                                  "当前 macOS 版本不支持物理屏软断开。")
                return false
            }
            let snap = backend.snapshot()
            let remainingActive = snap.active.filter { $0 != id }
            guard !remainingActive.isEmpty else {
                errorMessage = tr("Cannot disconnect the only active display. Use Privacy Virtual Screen instead.",
                                  "不能断开唯一活跃的显示器。请使用「断开物理屏（虚拟屏接管）」。")
                return false
            }
            if let currentBrightness = backend.getBrightness(id) {
                savedBrightness[id] = currentBrightness
                _ = backend.setBrightness(id, value: 0)
            }
            guard backend.setDisplayEnabled(id, enabled: false) else {
                if let prior = savedBrightness.removeValue(forKey: id) {
                    _ = backend.setBrightness(id, value: prior)
                }
                errorMessage = tr("macOS declined to disconnect this display.", "macOS 拒绝断开此显示器。")
                return false
            }
            disconnectedIDs.insert(id)
            persistRecoveryState()
            statusMessage = tr("Display soft-disconnected.", "已软断开该显示器。")
            refreshDisplays()
            onStateChanged?()
            return true
        }
    }

    @discardableResult
    func setStandaloneVirtualDisplay(_ enabled: Bool) -> Bool {
        cancelPendingDisconnect()
        guard !isTransitioning else { return false }
        errorMessage = ""
        statusMessage = ""
        if enabled {
            guard backend.supportsVirtualDisplay else {
                errorMessage = tr("Virtual display creation is not available on this macOS build.",
                                  "当前 macOS 版本不支持创建虚拟显示器。")
                return false
            }
            if virtualDisplay == nil {
                let mainSize = backend.primaryPhysicalSize(excluding: nil)
                let spec = virtualPreset.logicalSize(matching: mainSize)
                guard let session = backend.createVirtualDisplay(width: spec.width, height: spec.height,
                                                                 sizeInMillimeters: spec.mm) else {
                    errorMessage = tr("Could not create the virtual display.", "无法创建虚拟显示器。")
                    return false
                }
                virtualDisplay = session
            }
            standaloneVirtualActive = true
            statusMessage = tr("Virtual HiDPI display connected.", "虚拟 HiDPI 显示器已连接。")
            refreshDisplays()
            onStateChanged?()
            return true
        } else {
            // If physical displays are disconnected and relying on this virtual screen, restore them first!
            if !disconnectedIDs.isEmpty {
                _ = restoreAllPhysicalDisplays(silent: true)
            }
            standaloneVirtualActive = false
            if !privacyActive {
                virtualDisplay?.invalidate()
                virtualDisplay = nil
                virtualDisplayForPrivacy = false
            }
            statusMessage = tr("Virtual display removed.", "虚拟显示器已移除。")
            refreshDisplays()
            onStateChanged?()
            return true
        }
    }

    @discardableResult
    func sleepDisplaysNow() async -> Bool {
        errorMessage = ""
        let ok = await backend.sleepDisplaysNow()
        if !ok {
            errorMessage = tr("Could not put displays to sleep.", "未能立即熄屏。")
        }
        return ok
    }

    /// Delays briefly before invoking display sleep so a menu/button click's mouse-up
    /// event does not immediately wake the display back up.
    func requestSleepDisplays(delayMillis: Int = 300) {
        Task { @MainActor in
            if delayMillis > 0 {
                try? await Task.sleep(for: .milliseconds(delayMillis))
            }
            _ = await sleepDisplaysNow()
        }
    }

    private func persistRecoveryState() {
        if disconnectedIDs.isEmpty {
            prefs.removeObject(forKey: Key.disconnectedIDs)
            prefs.removeObject(forKey: Key.savedBrightness)
        } else {
            prefs.set(disconnectedIDs.map { Int($0) }, forKey: Key.disconnectedIDs)
            let encoded = Dictionary(uniqueKeysWithValues: savedBrightness.map { (String($0.key), Double($0.value)) })
            prefs.set(encoded, forKey: Key.savedBrightness)
        }
    }

    private func loadPersistedRecoveryState() {
        if let rawIDs = prefs.array(forKey: Key.disconnectedIDs) as? [Int] {
            disconnectedIDs = Set(rawIDs.compactMap { $0 > 0 ? CGDirectDisplayID($0) : nil })
        }
        if let rawBrightness = prefs.dictionary(forKey: Key.savedBrightness) as? [String: Double] {
            for (key, val) in rawBrightness {
                if let id = UInt32(key), val.isFinite {
                    savedBrightness[id] = Float(max(0, min(1, val)))
                }
            }
        }
    }

    /// CLI recovery entry point: `Wickwatch --restore-displays`
    static func runRestoreCLI() -> Int32 {
        let backend = MacDisplayBackend.shared
        let prefs = UserDefaults.standard
        let snap = backend.snapshot()
        var targets = Set(snap.online)
        if let saved = prefs.array(forKey: Key.disconnectedIDs) as? [Int] {
            for raw in saved where raw > 0 { targets.insert(CGDirectDisplayID(raw)) }
        }
        let savedBrightness = (prefs.dictionary(forKey: Key.savedBrightness) as? [String: Double]) ?? [:]
        var restored = 0
        for id in targets.sorted() {
            if backend.setDisplayEnabled(id, enabled: true) {
                restored += 1
            }
            if let val = savedBrightness[String(id)], val.isFinite {
                _ = backend.setBrightness(id, value: Float(max(0, min(1, val))))
            }
        }
        prefs.removeObject(forKey: Key.disconnectedIDs)
        prefs.removeObject(forKey: Key.savedBrightness)
        print("Restored displays (\(restored) checked): OK")
        return EX_OK
    }
}
