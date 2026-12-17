import Foundation

enum DownloadCapacity: Equatable {
    case sufficient
    case low(availableBytes: Int64)
    case unknown

    init(downloadBytes: Int64?, diskBytes: Int64?, availableBytes: Int64?) {
        guard let downloadBytes, downloadBytes > 0, let diskBytes, diskBytes > 0,
            let availableBytes, availableBytes >= 0
        else {
            self = .unknown
            return
        }
        self =
            availableBytes < max(downloadBytes, diskBytes)
            ? .low(availableBytes: availableBytes) : .sufficient
    }

    private static func storageLocation(home: URL) throws -> URL {
        var location = home.appending(
            path: "Library/Application Support/AccessLint/VoiceOverVM/hosted")
        while true {
            do {
                let directory = location.resolvingSymlinksInPath()
                guard try directory.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true
                else { throw CocoaError(.fileReadUnknown) }
                return directory
            } catch CocoaError.fileReadNoSuchFile {
                guard location.path != home.path else { throw CocoaError(.fileReadNoSuchFile) }
                location.deleteLastPathComponent()
            }
        }
    }

    static func availableBytes() async -> Int64? {
        await Task.detached {
            guard let home = ProcessInfo.processInfo.environment["HOME"], home.hasPrefix("/"),
                let location = try? storageLocation(home: URL(filePath: home))
            else { return nil }
            let capacity = try? location.resourceValues(forKeys: [
                .volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey,
            ])
            if let available = capacity?.volumeAvailableCapacityForImportantUsage, available >= 0 {
                return available
            }
            return capacity?.volumeAvailableCapacity.map(Int64.init)
        }.value
    }
}
