import SwiftUI
import AppKit

extension DesktopLyricsManager {
func toggleSettings() {
        if isShowingSettings {
            closeSettings()
        } else {
            // 防抖：若刚刚因点击外部调色盘关闭，避免重复开启
            if Date().timeIntervalSince(lastClosedTimestamp) < 0.25 {
                return
            }
            isShowingSettings = true
        }
    }

    func closeSettings() {
        lastClosedTimestamp = Date()
        isShowingSettings = false
    }

    func resetPositionAndSize() {
        guard let panel = panel else { return }
        let mainScreen = NSScreen.main ?? NSScreen.screens.first
        let screenFrame = mainScreen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let defaultWidth: CGFloat = 720
        let defaultHeight: CGFloat = 96
        let originX = screenFrame.midX - (defaultWidth / 2)
        let originY = screenFrame.minY + 40
        let newFrame = NSRect(x: originX, y: originY, width: defaultWidth, height: defaultHeight)

        panel.setFrame(newFrame, display: true, animate: true)
        self.windowWidth = defaultWidth
        self.windowHeight = defaultHeight
        self.fontSize = 22.0
        self.backgroundStyle = .frosted
        self.backgroundOpacity = 0.35
        saveCurrentFrame()
        if let sPanel = settingsPanel {
            positionSettingsPanel(sPanel)
        }
    }

    func updateSettingsPanelVisibility() {
        if isShowingSettings {
            showSettingsPanel()
            startOutsideClickMonitor()
        } else {
            stopOutsideClickMonitor()
            settingsPanel?.orderOut(nil)
        }
    }

    func startOutsideClickMonitor() {
        stopOutsideClickMonitor()

        // 监听点击外部应用、桌面或 Dock 区域
        outsideClickGlobalMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self = self, self.isShowingSettings, let sPanel = self.settingsPanel else { return }
                let mouseLoc = NSEvent.mouseLocation
                if !sPanel.frame.contains(mouseLoc) {
                    self.closeSettings()
                }
            }
        }

        // 监听点击本应用内其他窗口或面板
        outsideClickLocalMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] event in
            guard let self = self, self.isShowingSettings, let sPanel = self.settingsPanel else { return event }
            let mouseLoc = NSEvent.mouseLocation
            if !sPanel.frame.contains(mouseLoc) {
                self.closeSettings()
            }
            return event
        }
    }

    func stopOutsideClickMonitor() {
        if let globalMonitor = outsideClickGlobalMonitor {
            NSEvent.removeMonitor(globalMonitor)
            outsideClickGlobalMonitor = nil
        }
        if let localMonitor = outsideClickLocalMonitor {
            NSEvent.removeMonitor(localMonitor)
            outsideClickLocalMonitor = nil
        }
    }

    func showSettingsPanel() {
        if let existing = settingsPanel {
            positionSettingsPanel(existing)
            existing.orderFront(nil)
            return
        }

        let width: CGFloat = 320
        let height: CGFloat = 345
        let panel = DesktopLyricsPanel(
            contentRect: NSRect(x: 0, y: 0, width: width, height: height),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .floating + 1
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false

        let contentView = DesktopLyricsSettingsWindowView(manager: self) { [weak self] in
            self?.closeSettings()
        }
        .environment(ThemeManager.shared)
        .environment(LanguageManager.shared)

        let hostingView = DesktopLyricsHostingView(rootView: contentView)
        hostingView.frame = NSRect(x: 0, y: 0, width: width, height: height)
        hostingView.autoresizingMask = [.width, .height]
        hostingView.sizingOptions = []
        panel.contentView = hostingView

        self.settingsPanel = panel
        positionSettingsPanel(panel)
        panel.orderFront(nil)
    }

    func positionSettingsPanel(_ panel: NSPanel) {
        let width = panel.frame.width
        let height = panel.frame.height
        let screen = NSScreen.main ?? NSScreen.screens.first
        let sFrame = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        var posX = sFrame.midX - (width / 2)
        var posY = sFrame.midY - (height / 2)

        if let lyricsPanel = self.panel {
            let lFrame = lyricsPanel.frame
            posX = max(sFrame.minX + 16, min(sFrame.maxX - width - 16, lFrame.midX - (width / 2)))
            // 优先置于桌面歌词上方，若上方屏幕空间不足则置于下方
            if lFrame.maxY + height + 16 < sFrame.maxY {
                posY = lFrame.maxY + 10
            } else {
                posY = max(sFrame.minY + 16, lFrame.minY - height - 10)
            }
        }

        panel.setFrameOrigin(NSPoint(x: posX, y: posY))
    }

    func updatePanelLockState() {
        guard let panel = panel else { return }
        panel.ignoresMouseEvents = isLocked

        if isLocked {
            closeSettings()
        }
    }
}
