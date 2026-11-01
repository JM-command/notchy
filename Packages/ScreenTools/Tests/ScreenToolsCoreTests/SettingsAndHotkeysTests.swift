import XCTest
@testable import ScreenToolsCore

final class SettingsAndHotkeysTests: XCTestCase {
    func testClampedBringsValuesInRange() {
        var s = ScreenToolsSettings()
        s.spotlight.radius = 5000
        s.spotlight.opacity = 2
        s.spotlight.feather = 9999
        s.zoom.factor = 50
        s.zoom.lensSize = 1
        s.zoom.framesPerSecond = 500
        s.draw.lineWidth = 0
        let c = s.clamped()
        XCTAssertEqual(c.spotlight.radius, 600)
        XCTAssertEqual(c.spotlight.opacity, 0.95)
        XCTAssertEqual(c.spotlight.feather, 600)
        XCTAssertEqual(c.zoom.factor, ZoomGeometry.maxFactor)
        XCTAssertEqual(c.zoom.lensSize, 120)
        XCTAssertEqual(c.zoom.framesPerSecond, 60)
        XCTAssertEqual(c.draw.lineWidth, 1)
    }

    func testDefaultsAreStableUnderClamp() {
        let s = ScreenToolsSettings()
        XCTAssertEqual(s, s.clamped())
    }

    func testSettingsCodableRoundTrip() throws {
        var s = ScreenToolsSettings()
        s.zoom.factor = 3.5
        s.draw.kind = .arrow
        s.hotkeys.bindings[.toggleZoom] = Shortcut(keyCode: 8, modifiers: Shortcut.cmd | Shortcut.shift)
        let data = try JSONEncoder().encode(s)
        XCTAssertEqual(try JSONDecoder().decode(ScreenToolsSettings.self, from: data), s)
    }

    func testDefaultHotkeysAreValidAndDistinct() {
        let h = HotkeyConfig.default
        XCTAssertEqual(h.bindings.count, ScreenToolAction.allCases.count)
        XCTAssertTrue(h.conflicts().isEmpty)
        XCTAssertTrue(h.invalidActions().isEmpty)
    }

    func testDefaultHotkeysAreOptionPlusLetter() {
        for (_, s) in HotkeyConfig.default.bindings { XCTAssertEqual(s.modifiers, Shortcut.option) }
        XCTAssertEqual(HotkeyConfig.default.bindings[.toggleSpotlight]?.displayString, "⌥S")
    }

    func testConflictDetection() {
        var h = HotkeyConfig.default
        h.bindings[.toggleDraw] = h.bindings[.toggleZoom]
        let c = h.conflicts()
        XCTAssertEqual(c.count, 1)
        XCTAssertEqual(Set([c[0].0, c[0].1]), [.toggleDraw, .toggleZoom])
    }

    func testShortcutNeedsRealModifier() {
        XCTAssertFalse(Shortcut(keyCode: 1, modifiers: 0).isValid)
        XCTAssertFalse(Shortcut(keyCode: 1, modifiers: Shortcut.shift).isValid)
        XCTAssertTrue(Shortcut(keyCode: 1, modifiers: Shortcut.control).isValid)
    }

    func testDisplayString() {
        XCTAssertEqual(Shortcut(keyCode: 1, modifiers: Shortcut.control | Shortcut.option).displayString, "⌃⌥S")
        XCTAssertEqual(Shortcut(keyCode: 6, modifiers: Shortcut.cmd | Shortcut.shift).displayString, "⇧⌘Z")
    }
}

final class TabKeyPolicyTests: XCTestCase {
    func testTabTogglesOnlyWhenAloneAndNotEditing() {
        XCTAssertTrue(TabKeyPolicy.shouldToggleToolbar(keyCode: 48, hasModifiers: false, isEditingText: false))
        XCTAssertFalse(TabKeyPolicy.shouldToggleToolbar(keyCode: 48, hasModifiers: false, isEditingText: true))
        XCTAssertFalse(TabKeyPolicy.shouldToggleToolbar(keyCode: 48, hasModifiers: true, isEditingText: false))
        XCTAssertFalse(TabKeyPolicy.shouldToggleToolbar(keyCode: 49, hasModifiers: false, isEditingText: false))
    }
}
