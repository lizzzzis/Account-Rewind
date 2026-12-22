import XCTest
final class AccountRewindUITests: XCTestCase {
    let a = XCUIApplication()
    override func setUp() { super.setUp(); continueAfterFailure = false }
    func tap(_ id:String) {
        let item = a.buttons[id].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout:6),id)
        item.tap()
    }
    func testSessionAndAllChanges() {
        a.launchArguments = ["-appearance","dark","-AppleLanguages","(en)","-AppleLocale","en_US"]
        a.launch()
        XCTAssertTrue(a.buttons["dialog-10"].firstMatch.waitForExistence(timeout:6))
        Thread.sleep(forTimeInterval: 2.8)
        tap("end")
        tap("inspect")
        tap("about")
        tap("close-info")
        tap("groups")
        tap("sent")
        tap("close-sent")
        tap("remove-sent")
        tap("choose")
        tap("cancel")
        tap("choose")
        tap("apply")
        XCTAssertTrue(a.buttons["done"].waitForExistence(timeout:8))
        XCTAssertTrue(a.staticTexts["Changes Applied"].waitForExistence(timeout:6))
        for expected in ["2 Folders Restored","4 Chats Unarchived","Left 2 Groups","3 Messages Deleted"] {
            XCTAssertTrue(a.descendants(matching:.any).matching(NSPredicate(format:"label CONTAINS %@",expected)).firstMatch.waitForExistence(timeout:4),expected)
        }
        tap("done")
        XCTAssertTrue(a.buttons["dialog-0"].waitForExistence(timeout:6))
        XCTAssertFalse(a.buttons["dialog-100"].exists)
    }
    func testRewindResult() {
        a.launchArguments = ["-preview","-appearance","light", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        a.launch()
        let selection = a.buttons["selection-0"]
        XCTAssertTrue(selection.waitForExistence(timeout:6))
        XCTAssertEqual(selection.value as? String, "Selected")
        tap("profile-details")
        tap("close-profile")
        XCTAssertEqual(selection.value as? String, "Selected")
        tap("selection-0")
        XCTAssertFalse(a.buttons["close-profile"].exists)
        XCTAssertEqual(selection.value as? String, "Not selected")
        tap("profile-details")
        tap("close-profile")
        XCTAssertEqual(selection.value as? String, "Not selected")
        tap("selection-0")
        tap("choose")
        XCTAssertTrue(a.staticTexts["Apply Selected Changes?"].waitForExistence(timeout:5))
        tap("apply")
        XCTAssertTrue(a.buttons["done"].waitForExistence(timeout:8))
        XCTAssertTrue(a.staticTexts["Iris Reed"].firstMatch.waitForExistence(timeout:5))
        XCTAssertFalse(a.staticTexts["Iris FreeMoney"].exists)
        XCTAssertFalse(a.staticTexts["Left 2 Groups"].exists)
        XCTAssertFalse(a.staticTexts["Deleted 3 Messages"].exists)
        XCTAssertTrue(a.buttons["done"].isHittable)
        XCTAssertTrue(a.staticTexts["Changes Applied"].exists)
        XCTAssertTrue(a.staticTexts["Your groups and sent messages are unchanged"].exists)
        XCTAssertTrue(a.descendants(matching:.any).matching(NSPredicate(format:"label CONTAINS %@", "4 Chats Unarchived")).firstMatch.exists)
        XCTAssertTrue(a.descendants(matching:.any).matching(NSPredicate(format:"label CONTAINS %@", "2 Folders Restored")).firstMatch.exists)
        Thread.sleep(forTimeInterval: 1.45)
        let shot = XCTAttachment(screenshot:XCUIScreen.main.screenshot())
        shot.name = "Account-Rewind-Result"
        shot.lifetime = .keepAlways
        add(shot)
        tap("done")
        XCTAssertTrue(a.buttons["dialog-0"].waitForExistence(timeout:6))
    }

}
