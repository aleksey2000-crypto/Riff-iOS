import XCTest

final class NavigationTests:XCTestCase {
    @MainActor func testLibraryAndPlayer() {
        let app = XCUIApplication()
        app.launchArguments = ["-previewLibrary"]
        app.launch()
        func capture(_ name:String) {
            let image = XCTAttachment(screenshot:app.screenshot())
            image.name = name
            image.lifetime = .keepAlways
            add(image)
        }
        XCTAssertTrue(app.buttons["wave"].waitForExistence(timeout:10))
        capture("Home")
        for (i,tab) in ["Медиатека","Поиск","Профиль"].enumerated() {
            let button = app.buttons["tab"+String(i+1)]
            XCTAssertTrue(button.isHittable)
            button.tap()
            XCTAssertTrue(app.navigationBars[tab].waitForExistence(timeout:15))
            capture(tab)
        }
        app.buttons["openPlayer"].tap()
        let picker = app.segmentedControls.firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout:15))
        capture("Player")
        picker.buttons["Текст"].tap()
        XCTAssertTrue(app.descendants(matching:.any)["Я запомню эту минуту"].waitForExistence(timeout:15))
        capture("Lyrics")
        app.buttons["openQueue"].tap()
        XCTAssertTrue(app.buttons["queue1"].waitForExistence(timeout:15))
        capture("Queue")
        app.buttons["queue1"].tap()
        XCTAssertTrue(app.buttons["queue1"].exists)
    }
}
