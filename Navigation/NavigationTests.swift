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
        app.swipeUp()
        capture("Scroll")
        for (i,tab) in ["Медиатека","Поиск","Профиль"].enumerated() {
            let button = app.buttons["tab"+String(i+1)]
            XCTAssertTrue(button.isHittable)
            button.tap()
            XCTAssertTrue(app.navigationBars[tab].waitForExistence(timeout:15))
            capture(tab)
            if i == 0 {
                app.buttons["favorites"].tap()
                XCTAssertTrue(app.buttons["Играть"].waitForExistence(timeout:10))
                capture("Favorites")
            }
            if i == 2 {
                app.buttons["settings"].tap()
                XCTAssertTrue(app.navigationBars["Все настройки"].waitForExistence(timeout:10))
                capture("Settings")
            }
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
        app.buttons["История"].tap()
        XCTAssertTrue(app.buttons["Далее · 8"].waitForExistence(timeout:10))
        capture("History")
        func openPanel() -> XCUIElement {
            app.terminate()
            app.launch()
            XCTAssertTrue(app.buttons["tab3"].waitForExistence(timeout:15))
            app.buttons["tab3"].tap()
            app.buttons["settings"].tap()
            app.buttons["interface"].tap()
            let slider = app.sliders["navOpacity"]
            XCTAssertTrue(slider.waitForExistence(timeout:10))
            return slider
        }
        let slider = openPanel()
        capture("Panel")
        let before = slider.value as? String
        slider.adjust(toNormalizedSliderPosition:before == "60%" ? 1 : 0)
        let changed = slider.value as? String
        XCTAssertNotNil(changed)
        XCTAssertNotEqual(before,changed)
        capture("Changed")
        let restored = openPanel()
        XCTAssertEqual(restored.value as? String,changed)
        capture("Restored")
        app.buttons["tab0"].tap()
        app.swipeUp()
        capture("Transparent")
    }
}
