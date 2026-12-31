import Foundation

enum CaptureFolder {
    static var url: URL {
        let chosen = UserDefaults(suiteName: "com.apple.screencapture")?.string(forKey: "location")
        if let chosen, !chosen.isEmpty {
            let folder = URL(fileURLWithPath: (chosen as NSString).expandingTildeInPath, isDirectory: true)
            var isFolder: ObjCBool = false
            if FileManager.default.fileExists(atPath: folder.path, isDirectory: &isFolder), isFolder.boolValue {
                return folder
            }
        }
        return FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask)[0]
    }

    static func name(at date: Date, fileExtension: String, copy: Int = 1) -> String {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        return "Windhover \(format.string(from: date))\(copy > 1 ? " \(copy)" : "").\(fileExtension)"
    }

    static func freeFile(in folder: URL, fileExtension: String, at date: Date = Date()) -> URL {
        for copy in 1...99 {
            let file = folder.appendingPathComponent(name(at: date, fileExtension: fileExtension, copy: copy))
            if !FileManager.default.fileExists(atPath: file.path) { return file }
        }
        return folder.appendingPathComponent(name(at: date, fileExtension: fileExtension, copy: 100))
    }
}
