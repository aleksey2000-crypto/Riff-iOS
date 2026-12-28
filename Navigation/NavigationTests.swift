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
        XCTAssertTrue(app.staticTexts["Моя волна"].waitForExistence(timeout:10))
        capture("Home")
        for tab in ["Медиатека","Поиск","Профиль"] {
            app.tabBars.buttons[tab].tap()
            XCTAssertTrue(app.navigationBars[tab].waitForExistence(timeout:4))
            capture(tab)
        }
        app.buttons["openPlayer"].tap()
        let picker = app.segmentedControls.firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout:6))
        capture("Player")
        picker.buttons["Текст"].tap()
        XCTAssertTrue(app.staticTexts["Я запомню эту минуту"].waitForExistence(timeout:5))
        capture("Lyrics")
        picker.buttons["Очередь"].tap()
        XCTAssertTrue(app.staticTexts["Радиоволна"].waitForExistence(timeout:5))
        capture("Queue")
    }
}
