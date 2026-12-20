import Foundation
import Observation

/// How far along the downloads into each stack's folder are, by item id. Nothing here reads the
/// folder: the app doing the download publishes its progress and macOS hands it to whoever asked
/// about the folder, so an app that doesn't publish shows nothing. Chrome does.
@MainActor
@Observable
final class FolderProgress {
    private(set) var fractions: [String: Double] = [:]
    @ObservationIgnored private var subscribers: [String: Any] = [:]
    @ObservationIgnored private var running: [String: [ObjectIdentifier: Running]] = [:]

    private struct Running {
        let progress: Progress
        let observation: NSKeyValueObservation
    }

    func watch(_ paths: [String]) {
        for path in subscribers.keys where !paths.contains(path) {
            if let subscriber = subscribers.removeValue(forKey: path) { Progress.removeSubscriber(subscriber) }
            running[path] = nil
            refresh(path)
        }
        for path in paths where subscribers[path] == nil { subscribe(to: path) }
    }

    /// Both blocks are called on the main thread, by `addSubscriber`'s contract.
    private func subscribe(to path: String) {
        let folder = URL(fileURLWithPath: path, isDirectory: true)
        subscribers[path] = Progress.addSubscriber(forFileURL: folder) { [weak self] progress in
            MainActor.assumeIsolated { self?.start(progress, in: path) }
            let id = ObjectIdentifier(progress)
            return { MainActor.assumeIsolated { self?.finish(id, in: path) } }
        }
    }

    private func start(_ progress: Progress, in path: String) {
        // Changes arrive on whichever thread updates the proxy, which nothing promises is main.
        let observation = progress.observe(\.fractionCompleted) { @Sendable [weak self] _, _ in
            Task { @MainActor in self?.refresh(path) }
        }
        running[path, default: [:]][ObjectIdentifier(progress)] = Running(progress: progress, observation: observation)
        refresh(path)
    }

    private func finish(_ id: ObjectIdentifier, in path: String) {
        running[path]?[id] = nil
        refresh(path)
    }

    /// Written only when the whole percent changes: a fast download reports many times a second, and
    /// every write redraws the bar.
    private func refresh(_ path: String) {
        let combined = Self.combined((running[path] ?? [:]).values.map(\.progress.fractionCompleted))
        let id = "folder:" + path
        if fractions[id] != combined { fractions[id] = combined }
    }

    /// The average, in whole percents, or nil with nothing running. Not weighted by size, which a
    /// server often leaves out.
    nonisolated static func combined(_ fractions: [Double]) -> Double? {
        guard !fractions.isEmpty else { return nil }
        let average = fractions.map { min(max($0, 0), 1) }.reduce(0, +) / Double(fractions.count)
        return (average * 100).rounded(.down) / 100
    }
}
