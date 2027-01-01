import Cocoa
import FlutterMacOS
import Sparkle

class MainFlutterWindow: NSWindow {
  private var endToEndActivity: NSObjectProtocol?
  private let updates = AppUpdates()

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)
    registerImageClipboard(messenger: flutterViewController.engine.binaryMessenger)
    updates.register(messenger: flutterViewController.engine.binaryMessenger)

    super.awakeFromNib()

    if ProcessInfo.processInfo.environment["QUERAVUE_E2E"] == "1" {
      keepVisibleForEndToEndTests()
    }
  }

  // A hidden or covered window draws no frames, and every test pump waits for one (docs/testing.md).
  private func keepVisibleForEndToEndTests() {
    endToEndActivity = ProcessInfo.processInfo.beginActivity(
      options: [.userInitiated, .idleDisplaySleepDisabled],
      reason: "End-to-end tests need the window to keep drawing")
    level = .floating
    // A full-screen app elsewhere sits on its own Space; join it so the window stays on screen.
    collectionBehavior.formUnion([.canJoinAllSpaces, .fullScreenAuxiliary])
    NotificationCenter.default.addObserver(
      forName: NSApplication.didHideNotification, object: nil, queue: .main
    ) { [weak self] _ in
      // Unhiding inside the notification is ignored while the hide completes.
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { self?.bringToFront() }
    }
    DispatchQueue.main.async { [weak self] in self?.bringToFront() }
  }

  private func registerImageClipboard(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "queravue/clipboard", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      guard call.method == "writePng", let png = call.arguments as? FlutterStandardTypedData else {
        result(FlutterMethodNotImplemented)
        return
      }
      let pasteboard = NSPasteboard.general
      pasteboard.clearContents()
      result(pasteboard.setData(png.data, forType: .png))
    }
  }

  private func bringToFront() {
    NSApp.unhide(nil)
    NSApp.activate(ignoringOtherApps: true)
    makeKeyAndOrderFront(nil)
  }
}

private final class AppUpdates: NSObject, SPUUpdaterDelegate {
  private var controller: SPUStandardUpdaterController?
  private let betaKey = "QueravueBetaUpdates"

  func register(messenger: FlutterBinaryMessenger) {
    // Builds without the release's public key (development, tests) never contact the feed.
    let key = Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") as? String
    if key?.isEmpty == false {
      controller = SPUStandardUpdaterController(
        startingUpdater: true, updaterDelegate: self, userDriverDelegate: nil)
    }
    let channel = FlutterMethodChannel(name: "queravue/updates", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result)
    }
  }

  private func handle(_ call: FlutterMethodCall, result: FlutterResult) {
    guard let controller else {
      result(call.method == "status" ? nil : FlutterMethodNotImplemented)
      return
    }
    switch call.method {
    case "status":
      let asked = UserDefaults.standard.object(forKey: "SUEnableAutomaticChecks") != nil
      let automatic: Any = asked ? controller.updater.automaticallyChecksForUpdates : NSNull()
      result(["automaticChecks": automatic, "beta": UserDefaults.standard.bool(forKey: betaKey)])
    case "setAutomaticChecks":
      controller.updater.automaticallyChecksForUpdates = call.arguments as? Bool ?? false
      result(nil)
    case "setBeta":
      UserDefaults.standard.set(call.arguments as? Bool ?? false, forKey: betaKey)
      controller.updater.resetUpdateCycle()
      result(nil)
    case "checkNow":
      controller.checkForUpdates(nil)
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // Nil keeps SUFeedURL, the stable feed.
  func feedURLString(for updater: SPUUpdater) -> String? {
    guard UserDefaults.standard.bool(forKey: betaKey) else { return nil }
    return Bundle.main.object(forInfoDictionaryKey: "QueravueBetaFeedURL") as? String
  }

  // The app asks its own first-launch question (ADR 0045).
  func updaterShouldPromptForPermissionToCheck(forUpdates updater: SPUUpdater) -> Bool {
    false
  }
}
