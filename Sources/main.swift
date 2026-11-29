import AppKit
import Security
import ApplicationServices

struct Account: Codable {
    let name: String
    let login: String
}

final class Controller: NSObject, NSApplicationDelegate, NSTableViewDataSource {
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 570, height: 390), styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
    let table = NSTableView()
    let list = NSScrollView()
    let hint = NSTextField(wrappingLabelWithString: "选中账号后点击切换，助手会退出当前商店账号并登录所选账号。")
    let empty = NSTextField(wrappingLabelWithString: "还没有保存账号。点「添加账号」，输入常用的 Apple 账户即可开始。")
    let addAccountButton = NSButton()
    let status = NSTextField(wrappingLabelWithString: "")
    let go = NSButton()
    let remove = NSButton()
    let editAccountButton = NSButton()
    let copySecret = NSButton()
    var secretChange: Int?
    func query(_ login: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "local.storeaccount.switchhelper.password", kSecAttrAccount as String: login.lowercased()]
    }
    func checked(_ code: OSStatus) -> Bool {
        guard code != errSecSuccess else { return true }
        status.stringValue = "钥匙串操作未完成（" + String(code) + "）。"
        return false
    }
    func clearSecret() {
        let board = NSPasteboard.general
        if let change = secretChange, board.changeCount == change { board.clearContents() }
        secretChange = nil
    }
    func applicationWillTerminate(_ notification: Notification) { clearSecret() }
    @objc func copyPassword() {
        let i = table.selectedRow
        guard accounts.indices.contains(i) else { return }
        var lookup = query(accounts[i].login)
        lookup[kSecReturnData as String] = true
        var result: CFTypeRef?
        let code = SecItemCopyMatching(lookup as CFDictionary, &result)
        if code == errSecItemNotFound { status.stringValue = "该账号还没有保存密码。"; return }
        guard checked(code), let data = result as? Data, let value = String(data: data, encoding: .utf8) else { return }
        let board = NSPasteboard.general
        board.prepareForNewContents(with: .currentHostOnly)
        let item = NSPasteboardItem()
        item.setData(Data(), forType: .init("org.nspasteboard.ConcealedType"))
        item.setString(value, forType: .string)
        guard board.writeObjects([item]) else { status.stringValue = "密码复制失败，请重试。"; return }
        let change = board.changeCount
        secretChange = change
        DispatchQueue.main.asyncAfter(deadline: .now() + 30) { if self.secretChange == change { self.clearSecret() } }
        status.stringValue = "密码已复制，30 秒后清除。"
    }
    var accounts = [Account]()
    let key = "accounts.v1"

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let saved = UserDefaults.standard.data(forKey: key),
           let list = try? JSONDecoder().decode([Account].self, from: saved) { accounts = list }
        window.title = "商店换号助手"
        let root = NSStackView()
        root.orientation = .vertical
        root.alignment = .leading
        root.spacing = 11
        let view = window.contentView!
        root.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(root)
        NSLayoutConstraint.activate([root.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),root.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),root.topAnchor.constraint(equalTo: view.topAnchor, constant: 20)])
        func add(_ v: NSView, wide: Bool = false) {
            root.addArrangedSubview(v)
            if wide { v.widthAnchor.constraint(equalTo: root.widthAnchor).isActive = true }
        }
        let title = NSTextField(labelWithString: "我的商店账号")
        title.font = .systemFont(ofSize: 23, weight: .semibold)
        addAccountButton.title = "添加账号"
        addAccountButton.image = NSImage(systemSymbolName: "plus", accessibilityDescription: nil)
        addAccountButton.imagePosition = .imageLeading
        addAccountButton.bezelStyle = .rounded
        addAccountButton.target = self
        addAccountButton.action = #selector(addAccount)
        let heading = NSStackView(views: [title, NSView(), addAccountButton])
        add(heading, wide: true)
        for (id, label, width) in [("name","昵称",155), ("login","Apple 账户",335)] {
            let column = NSTableColumn(identifier: .init(id))
            column.title = label
            column.width = CGFloat(width)
            column.isEditable = false
            table.addTableColumn(column)
        }
        table.rowHeight = 32
        table.allowsEmptySelection = false
        table.usesAlternatingRowBackgroundColors = true
        table.dataSource = self
        table.target = self
        table.doubleAction = #selector(editAccount)
        list.documentView = table
        list.hasVerticalScroller = true
        list.borderType = .bezelBorder
        list.heightAnchor.constraint(equalToConstant: 150).isActive = true
        add(list, wide: true)
        add(empty, wide: true)
        go.title = "切换账号并自动填写"
        go.target = self
        go.action = #selector(openStore)
        remove.title = "移除账号"
        remove.target = self
        remove.action = #selector(deleteAccount)
        copySecret.title = "复制密码"
        copySecret.target = self
        copySecret.action = #selector(copyPassword)
        editAccountButton.title = "编辑账号"
        editAccountButton.target = self
        editAccountButton.action = #selector(editAccount)
        for b in [go,copySecret,editAccountButton,remove] { b.bezelStyle = .rounded }
        add(NSStackView(views: [go, editAccountButton, copySecret, remove]))
        go.contentTintColor = .controlAccentColor

        hint.textColor = .secondaryLabelColor
        add(hint, wide: true)

        status.textColor = .secondaryLabelColor
        add(status, wide: true)
        refresh()
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
    func refresh() {
        let row = table.selectedRow
        table.reloadData()
        hint.isHidden = accounts.isEmpty
        list.isHidden = accounts.isEmpty
        empty.isHidden = !accounts.isEmpty
        for control in [go, copySecret, editAccountButton, remove] { control.isHidden = accounts.isEmpty }
        if !accounts.isEmpty {
            table.selectRowIndexes(IndexSet(integer: max(0,min(row, accounts.count - 1))), byExtendingSelection: false)
        }
    }
    func numberOfRows(in tableView: NSTableView) -> Int { accounts.count }
    func tableView(_ tableView: NSTableView, objectValueFor column: NSTableColumn?, row: Int) -> Any? {
        let account = accounts[row]
        return column?.identifier.rawValue == "name" ? (account.name.isEmpty ? "—" : account.name) : account.login
    }
    func persist() {
        if let data = try? JSONEncoder().encode(accounts) { UserDefaults.standard.set(data, forKey: key) }
        refresh()
    }
    func updateAccount(at index: Int, nickname: String, identifier: String, newPassword: String) -> String? {
        let id = identifier.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !id.isEmpty else { return "请输入邮箱或手机号。" }
        if accounts.indices.contains(where: { $0 != index && accounts[$0].login.caseInsensitiveCompare(id) == .orderedSame }) {
            return "列表中已有这个账号，请使用其他账号或取消编辑。"
        }
        let original = accounts.indices.contains(index) ? accounts[index].login : id
        var changes: [String: Any] = [:]
        if original.lowercased() != id.lowercased() { changes[kSecAttrAccount as String] = id.lowercased() }
        if !newPassword.isEmpty { changes[kSecValueData as String] = Data(newPassword.utf8) }
        if !changes.isEmpty {
            var code = SecItemUpdate(query(original) as CFDictionary, changes as CFDictionary)
            if code == errSecItemNotFound {
                if newPassword.isEmpty { code = errSecSuccess }
                else {
                    var item = query(id)
                    item[kSecValueData as String] = Data(newPassword.utf8)
                    code = SecItemAdd(item as CFDictionary, nil)
                }
            }
            guard code == errSecSuccess else { return "钥匙串未能保存修改（" + String(code) + "）。" }
        }
        let record = Account(name: nickname.trimmingCharacters(in: .whitespacesAndNewlines), login: id)
        if index == accounts.count { accounts.append(record) } else { accounts[index] = record }
        persist()
        table.selectRowIndexes(IndexSet(integer: index), byExtendingSelection: false)
        return nil
    }
    @objc func addAccount() { showForm(for: nil) }
    @objc func editAccount() {
        let index = table.selectedRow
        guard accounts.indices.contains(index) else { return }
        showForm(for: index)
    }
    func showForm(for index: Int?) {
        if fillTimer != nil { stopFill("已结束自动填写。") }
        let alert = NSAlert()
        alert.messageText = index == nil ? "添加账号" : "编辑账号"
        alert.informativeText = index == nil ? "填写要切换到的 Apple 账户。密码保存在本机钥匙串，可稍后补填。" : "修改本机保存的资料。新密码留空会保留原密码。"
        let nickname = NSTextField(string: index.map { accounts[$0].name } ?? "")
        let identifier = NSTextField(string: index.map { accounts[$0].login } ?? "")
        let secret = NSSecureTextField()
        let form = NSStackView()
        form.orientation = .vertical
        form.alignment = .leading
        form.spacing = 5
        for (title, field) in [("邮箱或手机号", identifier), ("昵称（可选）", nickname), (index == nil ? "密码（可选）" : "新密码（可选）", secret)] {
            form.addArrangedSubview(NSTextField(labelWithString: title))
            form.addArrangedSubview(field)
            field.widthAnchor.constraint(equalToConstant: 320).isActive = true
        }
        form.frame.size = form.fittingSize
        alert.accessoryView = form
        alert.addButton(withTitle: index == nil ? "添加账号" : "保存修改")
        alert.addButton(withTitle: "取消").keyEquivalent = "\u{1b}"
        while alert.runModal() == .alertFirstButtonReturn {
            if let error = updateAccount(at: index ?? accounts.count, nickname: nickname.stringValue, identifier: identifier.stringValue, newPassword: secret.stringValue) {
                alert.informativeText = error
            } else {
                status.stringValue = index == nil ? "已添加并选中账号。" : "账号修改已保存。"
                break
            }
        }
        secret.stringValue = ""
    }
    @objc func deleteAccount() {
        let i = table.selectedRow
        guard accounts.indices.contains(i) else { return }
        let confirm = NSAlert()
        confirm.messageText = "移除这个账号？"
        confirm.informativeText = "将删除本机保存的 " + accounts[i].login + " 及其钥匙串密码。"
        confirm.addButton(withTitle: "取消")
        confirm.addButton(withTitle: "移除")
        guard confirm.runModal() == .alertSecondButtonReturn else { return }
        let code = SecItemDelete(query(accounts[i].login) as CFDictionary)
        guard code == errSecItemNotFound || checked(code) else { return }
        clearSecret()
        accounts.remove(at: i)
        persist()
        status.stringValue = "已从本机列表移除。"
    }
    var fillTimer: Timer?
    var pendingLogin: (sheet: AXUIElement, field: AXUIElement)?
    var advancedAccount = false
    var filledAccount = false
    func axValue(_ element: AXUIElement, _ key: CFString) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, key, &value) == .success else { return nil }
        return value
    }
    func stopFill(_ message: String) {
        pendingLogin = nil
        fillTimer?.invalidate()
        fillTimer = nil
        advancedAccount = false
        filledAccount = false
        go.title = "切换账号并自动填写"
        table.isEnabled = !accounts.isEmpty
        status.stringValue = message
    }
    enum SwitchStep { case inspectStore, waitForLogout, waitForFields }
    var switchStep = SwitchStep.inspectStore
    func children(_ element: AXUIElement) -> [AXUIElement] {
        axValue(element, kAXChildrenAttribute as CFString) as? [AXUIElement] ?? []
    }
    func storeActions(_ app: AXUIElement) -> [AXUIElement] {
        guard let raw = axValue(app, kAXMenuBarAttribute as CFString),
              CFGetTypeID(raw) == AXUIElementGetTypeID() else { return [] }
        let bar = raw as! AXUIElement
        guard let storeMenu = children(bar).first(where: {
            ["商店", "Store", "商店頁面"].contains(axValue($0, kAXTitleAttribute as CFString) as? String ?? "")
        }) else { return [] }
        return children(storeMenu).flatMap(children)
    }
    func navigateStore(_ app: AXUIElement) {
        let actions = storeActions(app)
        for item in actions {
            guard let title = axValue(item, kAXTitleAttribute as CFString) as? String,
                  axValue(item, kAXEnabledAttribute as CFString) as? Bool == true else { continue }
            let name = title.trimmingCharacters(in: CharacterSet(charactersIn: ".… "))
            if ["登录","登入","Sign In"].contains(name) {
                if AXUIElementPerformAction(item, kAXPressAction as CFString) == .success {
                    switchStep = .waitForFields
                    status.stringValue = "登录窗口已打开，等待账号输入框。"
                }
                return
            }
            if switchStep == .inspectStore && ["退出登录","注销","登出","Sign Out"].contains(name) {
                if AXUIElementPerformAction(item, kAXPressAction as CFString) == .success {
                    switchStep = .waitForLogout
                    status.stringValue = "正在退出商店账号。如有确认窗口，请在商店中确认。"
                }
                return
            }
        }
    }
    func controls(in root: AXUIElement) -> [AXUIElement] {
        var pending = [root]
        var result: [AXUIElement] = []
        while let node = pending.popLast(), result.count < 300 {
            result.append(node)
            pending.append(contentsOf: children(node))
        }
        return result
    }
    func loginSheet(_ app: AXUIElement) -> AXUIElement? {
        guard let windows = axValue(app, "AXWindows" as CFString) as? [AXUIElement] else { return nil }
        for window in windows {
            let sheets = axValue(window, "AXSheets" as CFString) as? [AXUIElement] ?? []
            if let sheet = sheets.first { return sheet }
            if let sheet = children(window).first(where: { axValue($0, "AXRole" as CFString) as? String == "AXSheet" }) { return sheet }
        }
        return nil
    }
    func label(_ field: AXUIElement) -> String {
        ["AXPlaceholderValue", "AXTitle", "AXDescription", "AXIdentifier", "AXHelp"].compactMap {
            axValue(field, $0 as CFString) as? String
        }.joined(separator: " ").lowercased()
    }
    func accountField(_ node: AXUIElement) -> Bool {
        guard axValue(node, "AXRole" as CFString) as? String == "AXTextField",
              axValue(node, "AXSubrole" as CFString) as? String != "AXSecureTextField" else { return false }
        return ["apple id","apple account","apple 账户","apple 账号","电子邮件","邮箱","电话号码","email","phone","appleid","appleaccount"].contains(where: label(node).contains)
    }
    func nextButton(_ node: AXUIElement) -> Bool {
        guard axValue(node, "AXRole" as CFString) as? String == "AXButton" else { return false }
        let title = axValue(node, "AXTitle" as CFString) as? String ?? ""
        if ["继续","繼續","下一步","Continue","Next"].contains(title) { return true }
        return ["登录","登入","Sign In"].contains(title) && axValue(node, "AXIdentifier" as CFString) as? String == "Primary Button"
    }
    func fillFocused(_ account: Account) {
        guard let store = NSWorkspace.shared.frontmostApplication,
              store.bundleURL?.standardizedFileURL.path == "/System/Applications/App Store.app" else { return }
        let storeAX = AXUIElementCreateApplication(store.processIdentifier)
        guard let sheet = loginSheet(storeAX) else {
            if switchStep != .waitForFields { navigateStore(storeAX) }
            return
        }
        let nodes = controls(in: sheet)
        let passwordField = nodes.first { node in
            let description = label(node)
            return axValue(node, "AXSubrole" as CFString) as? String == "AXSecureTextField"
                && ["password","密码","密碼"].contains(where: description.contains)
        }
        if let pending = pendingLogin {
            guard CFEqual(sheet, pending.sheet), let field = passwordField, CFEqual(field, pending.field) else {
                stopFill("登录窗口已切换，请查看 App Store。")
                return
            }
            let buttons = nodes.filter { node in
                guard axValue(node, "AXRole" as CFString) as? String == "AXButton" else { return false }
                return ["AXTitle", "AXDescription"].contains { key in
                    let title = axValue(node, key as CFString) as? String ?? ""
                    return ["登录", "登入", "Sign In"].contains(title.trimmingCharacters(in: .whitespacesAndNewlines))
                }
            }
            guard buttons.count == 1, let button = buttons.first,
                  axValue(button, "AXEnabled" as CFString) as? Bool == true else { return }
            stopFill("正在提交登录。")
            let pressed = AXUIElementPerformAction(button, kAXPressAction as CFString)
            status.stringValue = pressed == .success ? "已点击登录，请查看 App Store 的结果。" : "自动点击未获确认，请查看 App Store。"
            return
        }
        if let field = passwordField, filledAccount {
            var lookup = query(account.login)
            lookup[kSecReturnData as String] = true
            var result: CFTypeRef?
            let code = SecItemCopyMatching(lookup as CFDictionary, &result)
            guard code == errSecSuccess, let data = result as? Data, let secret = String(data: data, encoding: .utf8) else {
                stopFill(code == errSecItemNotFound ? "请先为此账号保存密码。" : "钥匙串读取失败（" + String(code) + "）。")
                return
            }
            guard NSWorkspace.shared.frontmostApplication?.processIdentifier == store.processIdentifier else { return }
            let success = AXUIElementSetAttributeValue(field, kAXValueAttribute as CFString, secret as CFString) == .success
            guard success else { stopFill("系统登录框拒绝自动填写，可使用「复制密码」。"); return }
            pendingLogin = (sheet, field)
            status.stringValue = "密码已填入，等待登录按钮可用。"
            return
        }
        guard let field = nodes.first(where: accountField) else { return }
        switchStep = .waitForFields
        if !filledAccount {
            guard AXUIElementSetAttributeValue(field, kAXValueAttribute as CFString, account.login as CFString) == .success else { return }
            filledAccount = true
        }
        guard !advancedAccount, passwordField == nil,
              axValue(field, kAXValueAttribute as CFString) as? String == account.login,
              let button = nodes.first(where: nextButton),
              axValue(button, "AXEnabled" as CFString) as? Bool == true else { return }
        if AXUIElementPerformAction(button, kAXPressAction as CFString) == .success {
            advancedAccount = true
            status.stringValue = "账号已提交，正在等待密码框。"
        }
    }
    @objc func openStore() {
        if fillTimer != nil { stopFill("已取消自动填写。"); return }
        let i = table.selectedRow
        guard accounts.indices.contains(i) else { return }
        let account = accounts[i]
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        guard AXIsProcessTrustedWithOptions(options) else {
            status.stringValue = "请在「隐私与安全性 → 辅助功能」允许本助手，再点自动填写。"
            return
        }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.AppStore") else { status.stringValue = "找不到 App Store。"; return }
        go.title = "取消自动填写"
        table.isEnabled = false
        advancedAccount = false
        filledAccount = false
        switchStep = .inspectStore
        let deadline = Date().addingTimeInterval(120)
        status.stringValue = "等待 App Store 登录框，请点账号输入框。"
        fillTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { _ in
            if Date() >= deadline { self.stopFill("等待登录框超时，请重新开始自动填写。"); return }
            self.fillFocused(account)
        }
        NSWorkspace.shared.openApplication(at: url, configuration: .init()) { _, error in
            if error != nil { DispatchQueue.main.async { self.stopFill("打开 App Store 失败。") } }
        }
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
extension NSBox {
    static func separator() -> NSBox { let line = NSBox(); line.boxType = .separator; return line }
}
let app = NSApplication.shared
app.setActivationPolicy(.regular)
let bar = NSMenu()
func submenu(_ title: String) -> NSMenu {
    let item = NSMenuItem(); bar.addItem(item); let m = NSMenu(title: title); item.submenu = m; return m
}
let main = submenu("商店换号助手")
main.addItem(withTitle: "退出", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
let edit = submenu("编辑")
for (title,action,key) in [("剪切","cut:","x"),("复制","copy:","c"),("粘贴","paste:","v"),("全选","selectAll:","a")] { edit.addItem(withTitle: title, action: Selector(action), keyEquivalent: key) }
app.mainMenu = bar
let controller = Controller()
app.delegate = controller
app.run()
