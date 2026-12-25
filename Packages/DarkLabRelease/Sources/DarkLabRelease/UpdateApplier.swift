import Foundation

public enum UpdateApplier {
    public static let applicationsDestination = "/Applications/DarkLab.app"

    public static func macOSReplaceScript(
        pid: Int32,
        dmgPath: String,
        mountPoint: String,
        destination: String = applicationsDestination
    ) -> String {
        """
        #!/bin/bash
        set -euo pipefail
        while kill -0 \(pid) 2>/dev/null; do sleep 1; done
        hdiutil attach "\(dmgPath)" -nobrowse -readonly -mountpoint "\(mountPoint)"
        APP="$(find "\(mountPoint)" -maxdepth 2 -name 'DarkLab.app' -type d | head -n 1)"
        if [[ -z "$APP" ]]; then hdiutil detach "\(mountPoint)" -quiet || true; exit 1; fi
        rm -rf "\(destination)"
        ditto "$APP" "\(destination)"
        hdiutil detach "\(mountPoint)" -quiet || true
        open "\(destination)"
        """
    }

    public static func installAndRelaunch(dmgURL: URL) throws {
        let staging = FileManager.default.temporaryDirectory
            .appendingPathComponent("darklab-apply-\(UUID().uuidString)")
        let mount = staging.appendingPathComponent("mnt")
        try FileManager.default.createDirectory(at: mount, withIntermediateDirectories: true)
        let scriptURL = staging.appendingPathComponent("replace.sh")
        let script = macOSReplaceScript(
            pid: ProcessInfo.processInfo.processIdentifier,
            dmgPath: dmgURL.path,
            mountPoint: mount.path
        )
        try script.write(to: scriptURL, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/bash")
        proc.arguments = [scriptURL.path]
        try proc.run()
    }
}
