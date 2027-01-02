import XCTest

@MainActor
final class NavigationUITests: XCTestCase {
    private let app = XCUIApplication()

    private func launch(_ route: String = "activity-list") {
        continueAfterFailure = false
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launchEnvironment["AUST_UI_TEST_URL"] = "austhelper://\(route)"
        app.launch()
    }

    private func element(_ id: String) -> XCUIElement {
        let item = app.descendants(matching: .any).matching(identifier: id).firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 8), "Missing \(id)")
        return item
    }

    private func openDetail() {
        element("activity-preview").tap()
        XCTAssertTrue(app.navigationBars["活动详情"].waitForExistence(timeout: 5))
    }

    func testHomeSquareAndBack() {
        launch()
        let square = element("open-activity-square")
        if !square.isHittable { app.swipeUp() }
        square.tap()
        openDetail()
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(element("activity-preview").isHittable)
    }

    func testActivitiesTab() {
        launch()
        app.tabBars.buttons["二课"].tap()
        let search = app.textFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        XCTAssertGreaterThanOrEqual(search.frame.minY, app.navigationBars.firstMatch.frame.maxY - 1)
        element("activity-record").tap()
        XCTAssertTrue(app.navigationBars["二课成绩"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        app.segmentedControls.buttons["我的活动"].tap()
        XCTAssertTrue(app.segmentedControls.buttons["我的活动"].isSelected)
        XCTAssertFalse(search.exists)
        openDetail()
        let notices = element("activity-notices")
        if !notices.isHittable { app.swipeUp() }
        notices.tap()
        XCTAssertTrue(app.navigationBars["活动公告"].waitForExistence(timeout: 5))
    }

    func testGradeSearchStaysBelowTitle() {
        launch("grade-list")
        app.buttons["成绩查询"].tap()
        let title = app.navigationBars["成绩查询"]
        let search = app.textFields.firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        let top = search.frame.minY
        XCTAssertGreaterThanOrEqual(top, title.frame.maxY - 1)
        app.swipeUp()
        XCTAssertEqual(search.frame.minY, top, accuracy: 1)
        search.tap()
        search.typeText("24")
        XCTAssertTrue(app.staticTexts["课程 24"].waitForExistence(timeout: 5))
        XCTAssertEqual(search.frame.minY, top, accuracy: 1)
        app.buttons["清除搜索"].tap()
        XCTAssertTrue(app.staticTexts["课程 1"].waitForExistence(timeout: 5))
        XCTAssertEqual(search.frame.minY, top, accuracy: 1)
    }

    func testSwitchWeeksAndKeepSelection() {
        launch()
        app.tabBars.buttons["课表"].tap()
        let picker = element("week-picker")
        XCTAssertEqual(picker.label, "第 10 周")
        XCTAssertEqual(picker.frame.midX, app.frame.midX, accuracy: 1)
        element("previous-week").tap()
        XCTAssertEqual(picker.label, "第 9 周")
        XCTAssertEqual(picker.frame.midX, app.frame.midX, accuracy: 1)
        element("next-week").tap()
        XCTAssertEqual(picker.label, "第 10 周")
        picker.tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "第 1 周")).firstMatch.tap()
        XCTAssertEqual(picker.label, "第 1 周")
        XCTAssertFalse(element("previous-week").isEnabled)
        app.tabBars.buttons["首页"].tap()
        app.tabBars.buttons["课表"].tap()
        XCTAssertEqual(element("week-picker").label, "第 1 周")
        picker.tap()
        app.buttons["回到本周"].tap()
        XCTAssertEqual(picker.label, "第 10 周")
    }
}
