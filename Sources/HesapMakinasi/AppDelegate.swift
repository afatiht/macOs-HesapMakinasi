import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var model: CalculatorModel?
    private var statusController: StatusItemController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let settings = AppSettings()
        let model = CalculatorModel(settings: settings)
        let controller = StatusItemController(model: model)
        self.model = model
        self.statusController = controller
        controller.showOnLaunchIfNeeded()
    }

    /// Uygulama çalışırken yeniden açılırsa (Finder, Spotlight, Launchpad) hesap makinesini gösterir.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        statusController?.showPanel()
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        model?.saveNow()
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
        true
    }
}
