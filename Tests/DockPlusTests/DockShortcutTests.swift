import XCTest
@testable import DockPlus

final class DockShortcutTests: XCTestCase {
    private func item(_ id: String, _ kind: DockItem.Kind = .app, pinned: Bool = true) -> DockItem {
        DockItem(id: id, kind: kind, url: nil, name: "", isPinned: pinned, isRunning: false, pid: nil)
    }

    func testOnlyPinnedAppsAreNumbered() {
        let items = [
            item("finder"), item("gap", .spacer), item("mail"), item("running", pinned: false),
            item("separator", .separator), item("downloads", .folder), item("trash", .trash),
        ]
        XCTAssertEqual(DockModel.numberedItems(items), ["finder": 1, "mail": 2])
    }

    func testNumbersStopAtNine() {
        let numbers = DockModel.numberedItems((1...12).map { item("app\($0)") })
        XCTAssertEqual(numbers.count, 9)
        XCTAssertEqual(numbers["app9"], 9)
        XCTAssertNil(numbers["app10"])
    }

    func testEveryShortcutButOffHasAKeyOfItsOwn() {
        XCTAssertNil(DockShortcut.off.key)
        XCTAssertEqual(Set(DockShortcut.allCases.compactMap(\.key)).count, DockShortcut.allCases.count - 1)
    }
}
