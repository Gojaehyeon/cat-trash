import Cocoa

struct Skin {
    let id: String
    let displayName: String
    let openImage: NSImage
    let closedImage: NSImage
}

final class CatTrashDelegate: NSObject, NSApplicationDelegate {

    private var skins: [Skin] = []
    private var currentSkinIndex: Int = 0
    private var revertWorkItem: DispatchWorkItem?

    private let skinDefaultsKey = "selectedSkinID"

    private var currentSkin: Skin { skins[currentSkinIndex] }

    func applicationDidFinishLaunching(_ notification: Notification) {
        loadSkins()
        guard !skins.isEmpty else {
            NSLog("CatTrash: no skins loaded")
            NSApp.terminate(nil)
            return
        }

        if let savedID = UserDefaults.standard.string(forKey: skinDefaultsKey),
           let idx = skins.firstIndex(where: { $0.id == savedID }) {
            currentSkinIndex = idx
        }

        setIcon(currentSkin.openImage)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return false
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        chomp(urls: urls)
    }

    func application(_ sender: NSApplication, openFiles filenames: [String]) {
        let urls = filenames.map { URL(fileURLWithPath: $0) }
        chomp(urls: urls)
        sender.reply(toOpenOrPrint: .success)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        boop()
        return true
    }

    private func boop() {
        setIcon(currentSkin.closedImage)
        scheduleRevert(after: 0.4)
    }

    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let menu = NSMenu()

        let empty = NSMenuItem(
            title: "휴지통 비우기",
            action: #selector(emptyTrashAction(_:)),
            keyEquivalent: ""
        )
        empty.target = self
        menu.addItem(empty)

        menu.addItem(NSMenuItem.separator())

        let header = NSMenuItem(title: "고양이 선택", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)

        for (i, skin) in skins.enumerated() {
            let item = NSMenuItem(
                title: skin.displayName,
                action: #selector(selectSkin(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.tag = i
            item.state = (i == currentSkinIndex) ? .on : .off
            menu.addItem(item)
        }

        return menu
    }

    @objc private func selectSkin(_ sender: NSMenuItem) {
        let i = sender.tag
        guard i >= 0, i < skins.count else { return }
        currentSkinIndex = i
        UserDefaults.standard.set(currentSkin.id, forKey: skinDefaultsKey)

        revertWorkItem?.cancel()
        revertWorkItem = nil
        setIcon(currentSkin.openImage)
    }

    @objc private func emptyTrashAction(_ sender: Any?) {
        let source = "tell application \"Finder\" to empty trash"
        guard let script = NSAppleScript(source: source) else { return }

        var errorDict: NSDictionary?
        _ = script.executeAndReturnError(&errorDict)

        if let err = errorDict {
            NSLog("CatTrash: empty trash failed: %@", err)
            return
        }

        playSatisfiedFeedback()
    }

    private func loadSkins() {
        let bundle = Bundle.main
        let definitions: [(id: String, name: String)] = [
            ("white", "흰둥이"),
            ("calico", "삼색이"),
        ]
        skins = definitions.compactMap { def in
            guard
                let openURL = bundle.url(forResource: "\(def.id)_open", withExtension: "png"),
                let closedURL = bundle.url(forResource: "\(def.id)_closed", withExtension: "png"),
                let openImg = NSImage(contentsOf: openURL),
                let closedImg = NSImage(contentsOf: closedURL)
            else {
                NSLog("CatTrash: skin '%@' missing assets", def.id)
                return nil
            }
            return Skin(id: def.id, displayName: def.name, openImage: openImg, closedImage: closedImg)
        }
    }

    private func chomp(urls: [URL]) {
        setIcon(currentSkin.closedImage)

        var trashedCount = 0
        for url in urls {
            do {
                try FileManager.default.trashItem(at: url, resultingItemURL: nil)
                trashedCount += 1
            } catch {
                NSLog("CatTrash: failed to trash %@: %@", url.path, String(describing: error))
            }
        }

        if trashedCount > 0 {
            NSSound(named: NSSound.Name("Pop"))?.play()
        }

        scheduleRevert(after: 1.4)
    }

    private func playSatisfiedFeedback() {
        setIcon(currentSkin.closedImage)
        NSSound(named: NSSound.Name("Glass"))?.play()
        scheduleRevert(after: 1.4)
    }

    private func scheduleRevert(after seconds: TimeInterval) {
        revertWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self = self else { return }
            self.setIcon(self.currentSkin.openImage)
        }
        revertWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    private func setIcon(_ image: NSImage) {
        NSApp.applicationIconImage = image
    }
}

let app = NSApplication.shared
let delegate = CatTrashDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
