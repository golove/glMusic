//
//  UpdateManager+Installer.swift
//  glMusic
//
//  Created by go love on 10/29/26.
//

import Foundation
import AppKit

// MARK: - Update Manager Installer Extension

extension UpdateManager {
    // MARK: - Public Process & Relaunch

    nonisolated func processAndRelaunch(downloadedFile: URL, isZip: Bool) async {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(
            "glMusic_update_\(UUID().uuidString)"
        )
        defer {
            try? FileManager.default.removeItem(at: downloadedFile)
        }

        do {
            try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
            let extractDir = tempDir.appendingPathComponent("extracted")
            try FileManager.default.createDirectory(at: extractDir, withIntermediateDirectories: true)

            let extractedAppURL = try await extractPackage(
                downloadedFile: downloadedFile,
                isZip: isZip,
                tempDir: tempDir,
                extractDir: extractDir
            )

            guard let newApp = extractedAppURL, isValidAppBundle(at: newApp) else {
                await updateStatusError("安装包内未找到有效的 glMusic.app".localized)
                return
            }

            guard verifyBundleIntegrity(at: newApp) else {
                await updateStatusError("新版本应用完整性或代码签名校验失败，已中止安装".localized)
                return
            }

            let targetAppURL = determineTargetAppURL()
            await MainActor.run {
                self.statusMessage = "更新完成，正在安全替换并重启应用...".localized
            }

            try launchRelaunchScript(newApp: newApp, targetAppURL: targetAppURL, tempDir: tempDir)
        } catch {
            await updateStatusError("安装更新失败: \(error.localizedDescription)")
        }
    }

    // MARK: - Extraction Helpers

    private nonisolated func extractPackage(
        downloadedFile: URL,
        isZip: Bool,
        tempDir: URL,
        extractDir: URL
    ) async throws -> URL? {
        if isZip {
            return try extractZip(downloadedFile: downloadedFile, extractDir: extractDir)
        } else {
            return try extractDmg(downloadedFile: downloadedFile, tempDir: tempDir, extractDir: extractDir)
        }
    }

    private nonisolated func extractZip(downloadedFile: URL, extractDir: URL) throws -> URL? {
        let ditto = Process()
        ditto.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        ditto.arguments = ["-x", "-k", downloadedFile.path, extractDir.path]
        try ditto.run()
        ditto.waitUntilExit()
        guard ditto.terminationStatus == 0 else {
            throw NSError(domain: "UpdateManager", code: -2, userInfo: [
                NSLocalizedDescriptionKey: "解压 ZIP 安装包失败"
            ])
        }
        return findAppBundle(in: extractDir)
    }

    private nonisolated func extractDmg(downloadedFile: URL, tempDir: URL, extractDir: URL) throws -> URL? {
        let mountDir = tempDir.appendingPathComponent("mount")
        try FileManager.default.createDirectory(at: mountDir, withIntermediateDirectories: true)

        let hdiutil = Process()
        hdiutil.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
        hdiutil.arguments = [
            "attach", downloadedFile.path, "-nobrowse", "-noverify", "-noautofsck", "-mountpoint", mountDir.path
        ]
        try hdiutil.run()
        hdiutil.waitUntilExit()
        guard hdiutil.terminationStatus == 0 else {
            throw NSError(domain: "UpdateManager", code: -3, userInfo: [
                NSLocalizedDescriptionKey: "挂载 DMG 安装镜像失败"
            ])
        }

        var extractedAppURL: URL?
        if let appCandidate = findAppBundle(in: mountDir) {
            let copiedApp = extractDir.appendingPathComponent("glMusic.app")
            let ditto = Process()
            ditto.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
            ditto.arguments = [appCandidate.path, copiedApp.path]
            try ditto.run()
            ditto.waitUntilExit()
            if ditto.terminationStatus == 0 {
                extractedAppURL = findAppBundle(in: extractDir)
            }
        }

        detachDmg(mountDir: mountDir)
        return extractedAppURL
    }

    private nonisolated func detachDmg(mountDir: URL) {
        let detach = Process()
        detach.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
        detach.arguments = ["detach", mountDir.path, "-force"]
        try? detach.run()
        detach.waitUntilExit()
    }

    // MARK: - Validation & Target Helpers

    private nonisolated func determineTargetAppURL() -> URL {
        var targetAppURL = Bundle.main.bundleURL
        if targetAppURL.path.contains("DerivedData") {
            targetAppURL = URL(fileURLWithPath: "/Applications/glMusic.app")
        }
        return targetAppURL
    }

    private nonisolated func updateStatusError(_ message: String) async {
        await MainActor.run {
            self.isDownloading = false
            self.errorMessage = message
        }
    }

    // MARK: - Bundle Inspection

    nonisolated func findAppBundle(in directory: URL) -> URL? {
        let directCandidate = directory.appendingPathComponent("glMusic.app")
        if isValidAppBundle(at: directCandidate) {
            return directCandidate
        }

        if let contents = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) {
            for item in contents where item.pathExtension == "app" && isValidAppBundle(at: item) {
                return item
            }
        }

        if let enumerator = FileManager.default.enumerator(
            at: directory,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) {
            for case let fileURL as URL in enumerator where fileURL.pathExtension == "app" {
                if isValidAppBundle(at: fileURL) {
                    return fileURL
                }
            }
        }
        return nil
    }

    nonisolated func isValidAppBundle(at url: URL) -> Bool {
        let infoPlist = url.appendingPathComponent("Contents/Info.plist")
        let macosDir = url.appendingPathComponent("Contents/MacOS")
        return FileManager.default.fileExists(atPath: infoPlist.path) &&
               FileManager.default.fileExists(atPath: macosDir.path)
    }

    nonisolated func verifyBundleIntegrity(at url: URL) -> Bool {
        guard isValidAppBundle(at: url) else { return false }

        let plistURL = url.appendingPathComponent("Contents/Info.plist")
        guard let plistData = try? Data(contentsOf: plistURL),
              let plist = try? PropertyListSerialization.propertyList(
                  from: plistData,
                  format: nil
              ) as? [String: Any],
              let bundleId = plist["CFBundleIdentifier"] as? String else {
            return false
        }

        guard bundleId == "com.golove.glMusic" || bundleId.contains("glMusic") else {
            print("⚠️ 升级包 Bundle ID 不匹配: \(bundleId)")
            return false
        }

        guard let executableName = plist["CFBundleExecutable"] as? String else { return false }
        let execURL = url.appendingPathComponent("Contents/MacOS/\(executableName)")
        guard FileManager.default.isExecutableFile(atPath: execURL.path) else {
            print("⚠️ 升级包主可执行文件缺失或无执行权限: \(execURL.path)")
            return false
        }

        return verifyCodeSignature(at: url)
    }

    private nonisolated func verifyCodeSignature(at url: URL) -> Bool {
        let codesign = Process()
        let pipe = Pipe()
        codesign.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
        codesign.arguments = ["--verify", "--deep", "--strict", url.path]
        codesign.standardError = pipe
        try? codesign.run()
        codesign.waitUntilExit()

        if codesign.terminationStatus != 0 {
            let errOutput = String(
                data: pipe.fileHandleForReading.readDataToEndOfFile(),
                encoding: .utf8
            ) ?? ""
            if errOutput.contains("code object is not signed at all") {
                print("ℹ️ 升级包未包含代码签名 (开源构建)，放行安装")
                return true
            }
            print("❌ 升级包代码签名校验受损: \(errOutput)")
            return false
        }
        return true
    }

    // MARK: - Script Generation & Relaunch

    private nonisolated func launchRelaunchScript(newApp: URL, targetAppURL: URL, tempDir: URL) throws {
        let scriptContent = """
        #!/bin/bash
        TARGET_PID=$1
        NEW_APP="$2"
        TARGET_APP="$3"
        TEMP_DIR="$4"
        BACKUP_APP="${TARGET_APP}.glmusic_backup"

        for idx in {1..40}; do
            if ! kill -0 "$TARGET_PID" 2>/dev/null; then
                break
            fi
            sleep 0.2
        done

        if kill -0 "$TARGET_PID" 2>/dev/null; then
            kill -9 "$TARGET_PID" 2>/dev/null || true
            sleep 0.3
        fi

        xattr -dr com.apple.quarantine "$NEW_APP" 2>/dev/null || true
        rm -rf "$BACKUP_APP" 2>/dev/null || true
        if [ -d "$TARGET_APP" ]; then
            mv "$TARGET_APP" "$BACKUP_APP" 2>/dev/null
        fi

        if /usr/bin/ditto "$NEW_APP" "$TARGET_APP" 2>/dev/null; then
            rm -rf "$BACKUP_APP" 2>/dev/null || true
            xattr -dr com.apple.quarantine "$TARGET_APP" 2>/dev/null || true
            open -n "$TARGET_APP" 2>/dev/null || open "$TARGET_APP"
        else
            if [ -d "$BACKUP_APP" ]; then
                rm -rf "$TARGET_APP" 2>/dev/null || true
                mv "$BACKUP_APP" "$TARGET_APP" 2>/dev/null
            fi
            open -n "$TARGET_APP" 2>/dev/null || open "$TARGET_APP"
        fi

        rm -rf "$TEMP_DIR" 2>/dev/null || true
        """

        let scriptURL = tempDir.appendingPathComponent("update_and_relaunch.sh")
        try scriptContent.write(to: scriptURL, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)

        let relaunchProcess = Process()
        relaunchProcess.executableURL = URL(fileURLWithPath: "/bin/bash")
        relaunchProcess.arguments = [
            scriptURL.path,
            "\(ProcessInfo.processInfo.processIdentifier)",
            newApp.path,
            targetAppURL.path,
            tempDir.path
        ]
        try relaunchProcess.run()

        Task { @MainActor in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                NSApp.terminate(nil)
            }
        }
    }
}
