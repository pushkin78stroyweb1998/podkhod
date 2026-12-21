#if canImport(UserNotifications)
import UserNotifications
import XCTest
@testable import Podkhod

final class NotificationCategoryTests: XCTestCase {
    func testEveryRemoteActionHasACategoryAndRevision() throws {
        let revision = UUID()
        let categories = NotificationDelegate.categories
        XCTAssertEqual(categories.count, RemoteScreen.allCases.count)
        for screen in RemoteScreen.allCases {
            let item = try XCTUnwrap(categories.first { $0.identifier == screen.rawValue })
            XCTAssertEqual(item.actions.map(\.identifier), screen.buttons.map(\.rawValue))
            XCTAssertTrue(item.actions.allSatisfy { !$0.options.contains(.foreground) })
            let content = NotificationDelegate.content(screen, revision: revision, title: "Тест", body: "", sound: false)
            XCTAssertEqual(content.categoryIdentifier, item.identifier)
            XCTAssertEqual(content.userInfo["revision"] as? String, revision.uuidString)
        }
    }
}
#endif
