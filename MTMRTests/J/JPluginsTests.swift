// MTMR-J: the preset contract for "j.*" widgets.
import XCTest

final class JPluginsTests: XCTestCase {
    private func parse(_ json: String) -> [BarItemDefinition]? { Data(json.utf8).barItemDefinitions() }

    func testJTypeBecomesPluginWithItsSettings() {
        let items = parse(#"[{"type": "j.clock", "showsDate": true, "max": 5, "width": 80, "align": "right"}]"#)
        guard case let .plugin(type, config)? = items?.first?.type else { return XCTFail("not a plugin: \(String(describing: items))") }
        XCTAssertEqual(type, "j.clock")
        XCTAssertTrue(config.bool("showsDate", false))
        XCTAssertEqual(config.number("max", 0), 5)
        // MTMR's own general parameters still apply to plugin items
        XCTAssertNotNil(items?.first?.additionalParameters[.width])
        XCTAssertNotNil(items?.first?.additionalParameters[.align])
    }

    func testMTMRTypesAreUntouched() {
        guard case .timeButton? = parse(#"[{"type": "timeButton"}]"#)?.first?.type else { return XCTFail() }
        XCTAssertNil(JPlugins.decoder(for: "timeButton", actions: []))
    }

    func testConfigGettersFallBackAndClamp() {
        let c = JConfig(["n": .number(500), "s": .number(1), "nan": .null, "b": .string("yes")])
        XCTAssertEqual(c.number("n", 1, in: 0...100), 100, "clamped to the range")
        XCTAssertEqual(c.number("missing", 7), 7, "missing key → default")
        XCTAssertEqual(c.string("s", "x"), "x", "wrong type → default")
        XCTAssertFalse(c.bool("b", false), "wrong type → default")
        XCTAssertEqual(c.number("nan", 2), 2)
    }

    func testIdentifiersAreNamespaced() {
        XCTAssertEqual(JPlugins.identifierBase("j.clock"), "mtmr-j.j.clock.")
    }
}
