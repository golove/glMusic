import AppKit
import SwiftUI

// MARK: - MenuBarIconManager Popover & Window Management

extension MenuBarIconManager: NSPopoverDelegate {
    @objc func handleStatusBarClick(_ sender: NSStatusBarButton) {
        guard let pop = popover, let button = statusItem?.button else { return }
        if pop.isShown {
            closePopover(sender)
        } else {
            showPopover(button: button)
        }
    }

    func showPopover(button: NSStatusBarButton) {
        guard let pop = popover else { return }

        // 1. 打开弹出层
        pop.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)

        // 2. 核心适配：全屏应用与跨 Space 置顶渲染
        configurePopoverWindow()
    }

    func closePopover(_ sender: Any?) {
        popover?.performClose(sender)
        stopEventMonitor()
    }

    func configurePopoverWindow() {
        guard let window = popover?.contentViewController?.view.window else { return }
        // 关键 1：允许穿透并显示在所有 Spaces（包括全屏浏览器、全屏视频等独立 FullScreen Spaces）
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        // 关键 2：窗口层级提升至 popUpMenu（高于全屏应用及普通浮动窗口，杜绝被遮挡）
        window.level = .popUpMenu
        // 关键 3：强制将窗口推至最顶层渲染并获取焦点
        window.orderFrontRegardless()
        window.makeKey()
    }

    // MARK: - Global Click Monitor (保障全屏应用下点击外部可靠关闭)

    func startEventMonitor() {
        stopEventMonitor()
        eventMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            guard let self = self, let pop = self.popover, pop.isShown else { return }

            // 若点击位置在状态栏按钮本身范围内，交由按钮本身的 target-action 切换关闭，避免竞态重复触发
            if let button = self.statusItem?.button, let window = button.window {
                let mouseLocation = NSEvent.mouseLocation
                let buttonScreenRect = window.convertToScreen(button.convert(button.bounds, to: nil))
                if buttonScreenRect.contains(mouseLocation) {
                    return
                }
            }

            pop.performClose(nil)
            self.stopEventMonitor()
        }
    }

    func stopEventMonitor() {
        if let monitor = eventMonitor {
            NSEvent.removeMonitor(monitor)
            eventMonitor = nil
        }
    }

    // MARK: - NSPopoverDelegate (全屏模式与生命周期管理)

    func popoverWillShow(_ notification: Notification) {
        configurePopoverWindow()
    }

    func popoverDidShow(_ notification: Notification) {
        configurePopoverWindow()
        startEventMonitor()
    }

    func popoverDidClose(_ notification: Notification) {
        stopEventMonitor()
    }
}

// MARK: - Menu Bar Item Label View

struct MenuBarIconLabelView: View {
    var playerManager: PlayerManager

    var body: some View {
        // 使用 18x18 全透明占位图，确保 SwiftUI 给状态栏按钮正确分配尺寸，
        // 同时底层完全透明，由 MenuBarIconManager 的 GPU 硬件图层唯一渲染，彻底杜绝双层重影
        Image(nsImage: MenuBarIconManager.shared.transparentPlaceholderImage)
            .onAppear {
                MenuBarIconManager.shared.attachToStatusBarIfNeeded()
                MenuBarIconManager.shared.updatePlaybackState(isPlaying: playerManager.isPlaying)
            }
            .onChange(of: playerManager.isPlaying) { _, isPlaying in
                MenuBarIconManager.shared.updatePlaybackState(isPlaying: isPlaying)
            }
    }
}
