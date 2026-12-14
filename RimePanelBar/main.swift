import Cocoa

let RIME_DIR = NSString(string: "~/Library/Rime").expandingTildeInPath

final class AppDelegate: NSObject, NSApplicationDelegate {
    var statusItem: NSStatusItem!
    var configWindow: ConfigWindowController?

    func applicationDidFinishLaunching(_ n: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let btn = statusItem.button {
            btn.title = "字"
            btn.toolTip = "鼠须管配置"
        }
        safeRebuildMenu()
        NSLog("[RimePanelBar] launched")
    }

    func rebuildMenu() {
        let menu = NSMenu()
        let title = NSMenuItem(title: "鼠须管配置", action: nil, keyEquivalent: "")
        title.isEnabled = false
        menu.addItem(title)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "打开配置窗口", action: #selector(openConfig), keyEquivalent: "p"))
        menu.addItem(NSMenuItem(title: "打开设置文件夹", action: #selector(openFolder), keyEquivalent: "f"))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "重新部署输入法", action: #selector(redeploy), keyEquivalent: "r"))
        menu.addItem(NSMenuItem(title: "检查更新…", action: #selector(checkUpdates), keyEquivalent: "u"))

        let subMenu = NSMenu()
        let tor = NSMenuItem(title: "候选横排 / 竖排", action: #selector(toggleLayout), keyEquivalent: "")
        tor.target = self
        subMenu.addItem(tor)
        let tt = NSMenuItem(title: "浅色 / 深色主题", action: #selector(toggleTheme), keyEquivalent: "")
        tt.target = self
        subMenu.addItem(tt)
        let sub = NSMenuItem(title: "快捷切换", action: nil, keyEquivalent: "")
        sub.submenu = subMenu
        menu.addItem(sub)

        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "退出", action: #selector(quit), keyEquivalent: "q"))

        menu.autoenablesItems = false
        for item in menu.items {
            if item.action != nil {
                item.target = self
                item.isEnabled = true
            }
        }
        statusItem.menu = menu
        NSLog("[RimePanelBar] menu built with %d items", menu.items.count)
    }

    func safeRebuildMenu() {
        let ok = RPBTryBlock { [weak self] in
            self?.rebuildMenu()
        }
        if !ok {
            NSLog("[RimePanelBar] rebuildMenu failed")
            let m = NSMenu()
            let open = NSMenuItem(title: "打开配置窗口", action: #selector(openConfig), keyEquivalent: "p")
            open.target = self
            m.addItem(open)
            m.addItem(.separator())
            let q = NSMenuItem(title: "退出", action: #selector(quit), keyEquivalent: "q")
            q.target = self
            m.addItem(q)
            statusItem.menu = m
        }
    }

    @objc func openConfig() {
        if configWindow == nil { configWindow = ConfigWindowController() }
        guard let w = configWindow?.window else { return }

        // .accessory 应用必须切成 .regular 才能真正成为前台应用，
        // 否则窗口虽然存在（AX 可见）但 CGWindowList 查不到、收不到鼠标事件。
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)

        w.makeKeyAndOrderFront(nil)
        w.orderFrontRegardless()
        w.center()

        // 首帧之后再次设为 key，确保拿到焦点
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            NSApp.activate(ignoringOtherApps: true)
            w.makeKey()
        }
    }

    @objc func checkUpdates() {
        // 转给配置窗口统一处理，保证提示信息一致
        if configWindow == nil { configWindow = ConfigWindowController() }
        configWindow?.runUpdateCheck(interactive: true)
    }

    @objc func openFolder() { NSWorkspace.shared.open(URL(fileURLWithPath: RIME_DIR)) }
    @objc func redeploy() { RimeConfig.redeploy() }

    @objc func toggleLayout() {
        let cur = RimeConfig.readCustom(RimeConfig.squirrelCustom)["style/candidate_list_layout"] ?? "stacked"
        RimeConfig.mergeWrite(RimeConfig.squirrelCustom, patch: ["style/candidate_list_layout": cur == "linear" ? "stacked" : "linear"])
        RimeConfig.redeploy()
    }

    @objc func toggleTheme() {
        let cur = RimeConfig.readCustom(RimeConfig.squirrelCustom)["style/color_scheme"] ?? ""
        let isDark = cur.contains("dark") || cur.contains("temple")
        let next = isDark ? "purity_of_form_custom" : "mojave_dark"
        RimeConfig.mergeWrite(RimeConfig.squirrelCustom, patch: ["style/color_scheme": next, "style/color_scheme_dark": next])
        RimeConfig.redeploy()
    }

    @objc func quit() { NSApp.terminate(nil) }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
