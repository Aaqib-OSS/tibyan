import Cocoa
import FlutterMacOS
import UniformTypeIdentifiers
import WidgetKit

/// The macOS side of the home widgets: `home_widget` has no macOS support,
/// so the app writes the widgets' keys into the App Group itself (channel
/// `app.tibyan/widget`) and receives their `tibyan://` links.
@main
class AppDelegate: FlutterAppDelegate {
  private var channel: FlutterMethodChannel?

  /// A link that arrived before Dart asked for it (a widget tap that
  /// launched the app).
  private var initialLink: String?
  private var dartAsked = false

  private var groupId: String {
    (Bundle.main.object(forInfoDictionaryKey: "AppGroupId") as? String)
      ?? "group.app.tibyan.tibyan"
  }

  /// Keeps macOS App Nap from freezing the app's timers while its window
  /// is hidden or behind others: the adhan is started by a 15-second check
  /// in Dart, and with App Nap it only sounded once the alert was clicked.
  /// The system may still sleep when idle.
  private var noNap: NSObjectProtocol?

  override func applicationDidFinishLaunching(_ notification: Notification) {
    noNap = ProcessInfo.processInfo.beginActivity(
      options: [.userInitiatedAllowingIdleSystemSleep],
      reason: "Prayer times: the adhan plays at its time")
    BackupExclusion.apply()
    if let controller = NSApplication.shared.windows
      .compactMap({ $0.contentViewController as? FlutterViewController }).first
    {
      let ch = FlutterMethodChannel(
        name: "app.tibyan/widget", binaryMessenger: controller.engine.binaryMessenger)
      ch.setMethodCallHandler { [weak self] call, result in
        self?.handle(call, result: result)
      }
      channel = ch
      let photos = FlutterMethodChannel(
        name: "app.tibyan/photos", binaryMessenger: controller.engine.binaryMessenger)
      photos.setMethodCallHandler { call, result in
        guard call.method == "saveImages",
          let args = call.arguments as? [String: Any],
          let paths = args["paths"] as? [String]
        else {
          result(FlutterMethodNotImplemented)
          return
        }
        PictureSaver.save(paths, result)
      }
      photosChannel = photos
    }
    super.applicationDidFinishLaunching(notification)
  }

  private var photosChannel: FlutterMethodChannel?

  override func application(_ application: NSApplication, open urls: [URL]) {
    guard let url = urls.first(where: { $0.scheme == "tibyan" }) else { return }
    // A widget tapped while the app waits in the menu bar: its window
    // comes back with what was tapped.
    bringBack(application)
    if dartAsked {
      channel?.invokeMethod("link", arguments: url.absoluteString)
    } else {
      initialLink = url.absoluteString
    }
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let defaults = UserDefaults(suiteName: groupId)
    switch call.method {
    case "save":
      if let entries = call.arguments as? [String: String] {
        for (key, value) in entries { defaults?.set(value, forKey: key) }
        WidgetCenter.shared.reloadAllTimelines()
      }
      result(nil)
    case "saveFile":
      // The widgets' pictures and fonts (widget_look_sync.dart), into the
      // App Group's `home_widget/`, their path under the key.
      guard let args = call.arguments as? [String: Any],
        let key = args["key"] as? String, let ext = args["ext"] as? String,
        let bytes = args["bytes"] as? FlutterStandardTypedData,
        let dir = FileManager.default
          .containerURL(forSecurityApplicationGroupIdentifier: groupId)?
          .appendingPathComponent("home_widget")
      else {
        result(nil)
        return
      }
      try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
      let url = dir.appendingPathComponent("\(key).\(ext)")
      try? bytes.data.write(to: url)
      defaults?.set(url.path, forKey: key)
      result(nil)
    case "appLanguage":
      // The app's own language for macOS (the app menu's name, system
      // panels), from the next launch: «التبيان» when the app is in Arabic,
      // whatever the Mac's language is.
      if let lang = call.arguments as? String {
        UserDefaults.standard.set([lang], forKey: "AppleLanguages")
      }
      result(nil)
    case "initialLink":
      dartAsked = true
      let link = initialLink
      initialLink = nil
      result(link)
    case "takePending":
      let pending = defaults?.string(forKey: "pending_actions")
      defaults?.set("", forKey: "pending_actions")
      result(pending)
    case "takeTasbih":
      // The counts made on «المسبحة» widget (CountTasbihIntent), for the
      // app's log (tasbih_platform.dart, `takePending`).
      let n = defaults?.integer(forKey: "tasbih_pending") ?? 0
      if n > 0 { defaults?.set(0, forKey: "tasbih_pending") }
      result(n)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // Closing the window never ends the app here: Dart decides
  // (lib/features/settings/desktop_background.dart): hide it (in the Dock,
  // or off the Dock in the menu bar) or quit. A click on the Dock icon
  // brings the window back, and ⌘Q quits.
  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return false
  }

  // ⌘Q goes to Dart, which may ask first while an alert is on
  // (desktop_background.dart). Logging out, restarting or shutting down
  // never waits on a question: the app ends at once.
  override func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    let system: Set<OSType> = [
      OSType(kAELogOut), OSType(kAEReallyLogOut), OSType(kAEShowRestartDialog),
      OSType(kAERestart), OSType(kAEShowShutdownDialog), OSType(kAEShutDown),
    ]
    if let event = NSAppleEventManager.shared().currentAppleEvent,
      let reason = event.attributeDescriptor(forKeyword: AEKeyword(kAEQuitReason))?.enumCodeValue,
      system.contains(reason)
    {
      return .terminateNow
    }
    return super.applicationShouldTerminate(sender)
  }

  override func applicationShouldHandleReopen(
    _ sender: NSApplication, hasVisibleWindows flag: Bool
  ) -> Bool {
    // Kept running in the menu bar (off the Dock): opened again from
    // Finder, Launchpad or Spotlight, the Dock icon comes back with the
    // window.
    if !flag { bringBack(sender) }
    return true
  }

  /// The Dock icon and the window back, in front.
  private func bringBack(_ app: NSApplication) {
    if app.activationPolicy() != .regular {
      app.setActivationPolicy(.regular)
    }
    for window in app.windows where window is MainFlutterWindow {
      window.makeKeyAndOrderFront(self)
    }
    app.activate(ignoringOtherApps: true)
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }
}

/// `app_links` (there for Windows and Linux) takes the system's URL events
/// on the Mac too as the app finishes launching, and keeps them: the
/// widgets' `tibyan://` links never reached `application(_:open:)`, so a
/// widget only brought the app forward. Registered after the plugins
/// (MainFlutterWindow.awakeFromNib), this takes them back at that same
/// moment, in time for the link that launched the app.
final class WidgetLinkTaker: NSObject, FlutterAppLifecycleDelegate {
  static let shared = WidgetLinkTaker()

  func handleWillFinishLaunching(_ notification: Notification) {
    NSAppleEventManager.shared().setEventHandler(
      self, andSelector: #selector(take(_:reply:)),
      forEventClass: AEEventClass(kInternetEventClass), andEventID: AEEventID(kAEGetURL))
  }

  @objc private func take(_ event: NSAppleEventDescriptor, reply: NSAppleEventDescriptor) {
    guard let text = event.paramDescriptor(forKeyword: keyDirectObject)?.stringValue,
      let url = URL(string: text)
    else { return }
    (NSApp.delegate as? AppDelegate)?.application(NSApp, open: [url])
  }
}

/// «Save» for the shared verse pictures: the reader chooses where, in the
/// system's save panel (one picture) or a folder (several). The sandbox
/// lets the app write there (com.apple.security.files.user-selected.read-write).
/// Answers the folder saved to, or nil when the reader cancelled.
enum PictureSaver {
  /// The reader's own Pictures folder (in the sandbox, HOME is the app's
  /// container).
  private static var pictures: URL? {
    guard let home = getpwuid(getuid())?.pointee.pw_dir else { return nil }
    return URL(fileURLWithPath: String(cString: home)).appendingPathComponent("Pictures")
  }

  static func save(_ paths: [String], _ result: @escaping FlutterResult) {
    let files = paths.map { URL(fileURLWithPath: $0) }
    guard !files.isEmpty else {
      result(nil)
      return
    }
    if files.count == 1 {
      let panel = NSSavePanel()
      panel.allowedContentTypes = [.png]
      panel.nameFieldStringValue = files[0].lastPathComponent
      panel.directoryURL = pictures
      panel.canCreateDirectories = true
      panel.begin { response in
        guard response == .OK, let target = panel.url else {
          result(nil)
          return
        }
        do {
          try? FileManager.default.removeItem(at: target)
          try FileManager.default.copyItem(at: files[0], to: target)
          result(target.deletingLastPathComponent().path)
        } catch {
          result(FlutterError(code: "save", message: error.localizedDescription, details: nil))
        }
      }
      return
    }
    let panel = NSOpenPanel()
    panel.canChooseDirectories = true
    panel.canChooseFiles = false
    panel.canCreateDirectories = true
    panel.allowsMultipleSelection = false
    panel.directoryURL = pictures
    panel.prompt = Locale.preferredLanguages.first?.hasPrefix("ar") == true ? "احفظ هنا" : "Save Here"
    panel.begin { response in
      guard response == .OK, let folder = panel.url else {
        result(nil)
        return
      }
      do {
        for file in files {
          let target = folder.appendingPathComponent(file.lastPathComponent)
          try? FileManager.default.removeItem(at: target)
          try FileManager.default.copyItem(at: file, to: target)
        }
        result(folder.path)
      } catch {
        result(FlutterError(code: "save", message: error.localizedDescription, details: nil))
      }
    }
  }
}

/// Keeps what the app can download or copy again out of the device's
/// backups (iCloud / Finder on iOS, Time Machine on macOS): the content.db
/// copy, the mushaf packs, the audio, the timing updates and the tasmee
/// models all live under Application Support (path_provider's
/// getApplicationSupportDirectory). Excluding the folder excludes all it
/// will hold. The reader's own data stays backed up: user.sqlite is in
/// Documents, the settings in UserDefaults.
enum BackupExclusion {
  static func apply() {
    let fm = FileManager.default
    guard var url = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
    else { return }
    // path_provider adds the bundle id on macOS.
    if let id = Bundle.main.bundleIdentifier { url.appendPathComponent(id) }
    try? fm.createDirectory(at: url, withIntermediateDirectories: true)
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    try? url.setResourceValues(values)
  }
}
