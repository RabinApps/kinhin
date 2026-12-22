import AppKit
import KinhinKit

/// The status menu's Tasks block (`design/exports/setup---menu.png`): what is running, what is next, the last
/// failure, Run Task and Open Tasks. Rebuilt each time the menu opens; absent when no task is configured.
@MainActor
extension AppDelegate {
    static let taskItemID = NSUserInterfaceItemIdentifier("tasksSection")

    func refreshTaskMenu() {
        let configURL = fleet.environment.configURL
        let probe = fleet.environment.daemonProbe
        Task {
            let model = TasksModel()
            model.configURL = configURL
            model.daemonProbe = probe
            await model.reload()
            if let menu { applyTaskMenu(to: menu, model: model) }
        }
    }

    /// Replaces the block, which sits under the VM list.
    func applyTaskMenu(to menu: NSMenu, model: TasksModel) {
        for item in menu.items where item.identifier == Self.taskItemID { menu.removeItem(item) }
        guard !model.rows.isEmpty,
            let anchor = menu.items.firstIndex(where: { $0.identifier?.rawValue == "vmSectionEnd" })
        else { return }
        var index = anchor + 1
        func add(_ item: NSMenuItem) {
            item.identifier = Self.taskItemID
            menu.insertItem(item, at: index)
            index += 1
        }
        func line(_ title: String) {
            let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            item.isEnabled = false
            add(item)
        }
        line(String(localized: "Tasks", bundle: .l10n, comment: "Sidebar section title"))
        if !model.daemonRunning {
            line(
                String(
                    localized: "  Not scheduled — the daemon isn't running", bundle: .l10n,
                    comment: "Status-bar menu row in the Tasks block"))
        } else {
            for row in model.rows where row.last?.status == .running {
                let badge = TaskText.badge(row.task)
                line(
                    String(
                        localized: "  Running: \(row.task.name) · \(badge)", bundle: .l10n,
                        comment: "Status-bar menu row; a task name and its isolation badge"))
            }
            if let next = model.stats.nextRun, let name = model.stats.nextTask {
                let when = AppFormat.relative(next)
                line(
                    String(
                        localized: "  Next: \(name) · \(when)", bundle: .l10n,
                        comment: "Status-bar menu row; a task name and a relative time"))
            }
            if let failed = model.rows.compactMap(\.last).filter({ $0.status == .failed || $0.status == .timedOut })
                .max(by: { $0.startedAt < $1.startedAt })
            {
                let at = failed.startedAt.formatted(date: .omitted, time: .shortened)
                line(
                    String(
                        localized: "  Last failed: \(failed.task) · \(at)", bundle: .l10n,
                        comment: "Status-bar menu row; a task name and a time"))
            }
            let run = NSMenuItem(
                title: String(localized: "Run Task", bundle: .l10n, comment: "Status-bar submenu of tasks"),
                action: nil, keyEquivalent: "")
            let submenu = NSMenu()
            for row in model.rows {
                let item = NSMenuItem(title: row.task.name, action: #selector(runTaskFromMenu(_:)), keyEquivalent: "")
                // No action leaves a task that cannot run greyed out.
                if row.task.runMode == .unavailable { item.action = nil }
                item.target = self
                item.representedObject = row.task.name
                submenu.addItem(item)
            }
            run.submenu = submenu
            add(run)
        }
        let open = NSMenuItem(
            title: String(localized: "Open Tasks…", bundle: .l10n, comment: "Status-bar menu item"),
            action: #selector(openTasksPage), keyEquivalent: "t")
        open.target = self
        add(open)
        add(.separator())
    }

    @objc func runTaskFromMenu(_ sender: NSMenuItem) {
        guard let name = sender.representedObject as? String else { return }
        Task {
            do {
                try await TaskStore().enqueueTrigger(task: name)
            } catch {
                AlertKit.present(
                    message: TaskErrorText.message(for: error),
                    title: String(
                        localized: "Couldn't ask for the run", bundle: .l10n,
                        comment: "Alert title when Run Task failed"))
            }
        }
    }

    @objc func openTasksPage() {
        openMainWindow()
        mainController?.tabs.select(.tasks)
    }
}
