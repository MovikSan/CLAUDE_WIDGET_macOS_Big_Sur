import Foundation
import Combine

class StatsReader: ObservableObject {
    @Published var stats: StatsCache?
    @Published var error: String?

    private var fileDescriptor: Int32 = -1
    private var dispatchSource: DispatchSourceFileSystemObject?

    private let filePath: String

    init(filePath: String = NSString(string: "~/.claude/stats-cache.json").expandingTildeInPath) {
        self.filePath = filePath
        loadStats()
        startWatching()
    }

    deinit {
        stopWatching()
    }

    func loadStats() {
        guard let data = FileManager.default.contents(atPath: filePath) else {
            error = "File not found: \(filePath)"
            return
        }
        do {
            stats = try JSONDecoder().decode(StatsCache.self, from: data)
            error = nil
        } catch {
            self.error = "Parse error: \(error.localizedDescription)"
        }
    }

    private func startWatching() {
        fileDescriptor = open(filePath, O_EVTONLY)
        guard fileDescriptor >= 0 else { return }

        dispatchSource = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fileDescriptor,
            eventMask: [.write, .rename],
            queue: .main
        )
        dispatchSource?.setEventHandler { [weak self] in
            guard let self = self else { return }
            self.loadStats()
            // After rename, fd points to old inode. Re-watch the new file.
            if let data = self.dispatchSource?.data, data.contains(.rename) {
                self.stopWatching()
                self.startWatching()
            }
        }
        dispatchSource?.setCancelHandler { [weak self] in
            if let fd = self?.fileDescriptor, fd >= 0 {
                close(fd)
            }
        }
        dispatchSource?.resume()
    }

    private func stopWatching() {
        dispatchSource?.cancel()
        dispatchSource = nil
    }
}
