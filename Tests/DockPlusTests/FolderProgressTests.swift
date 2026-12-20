import XCTest

@testable import DockPlus

final class FolderProgressTests: XCTestCase {
    func testNothingRunningShowsNoBar() {
        XCTAssertNil(FolderProgress.combined([]))
    }

    func testSeveralDownloadsShareOneBar() {
        XCTAssertEqual(FolderProgress.combined([0.25, 0.75]), 0.5)
    }

    func testRoundsDownToAWholePercent() {
        XCTAssertEqual(FolderProgress.combined([0.999]), 0.99)
        XCTAssertEqual(FolderProgress.combined([1]), 1)
    }

    /// A server that understates the size sends the fraction past 1.
    func testClampsAFractionOutOfRange() {
        XCTAssertEqual(FolderProgress.combined([1.5, -1]), 0.5)
    }

    /// A real publish into a watched folder, through macOS and back.
    @MainActor
    func testFollowsAPublishedDownloadAndStopsWithTheStack() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "FolderProgressTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let watcher = FolderProgress()
        watcher.watch([folder.path])

        let download = Progress(totalUnitCount: 100)
        download.kind = .file
        download.fileURL = folder.appending(path: "file.zip")
        download.completedUnitCount = 40
        download.publish()
        defer { download.unpublish() }

        let id = "folder:" + folder.path
        for _ in 0..<100 where watcher.fractions[id] != 0.4 { try await Task.sleep(for: .milliseconds(50)) }
        XCTAssertEqual(watcher.fractions, [id: 0.4])

        watcher.watch([])
        XCTAssertEqual(watcher.fractions, [:])
    }
}
