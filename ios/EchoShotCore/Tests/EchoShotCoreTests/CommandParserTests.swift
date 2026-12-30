import XCTest
@testable import EchoShotCore

final class CommandParserTests: XCTestCase {
    private struct Case: Decodable {
        struct Expected: Decodable {
            let type: String
            let seconds: Int?
        }
        let text: String
        let expected: Expected?
    }

    func testSharedCases() throws {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { root.deleteLastPathComponent() }
        let data = try Data(contentsOf: root.appendingPathComponent("shared/command-cases.json"))
        let cases = try JSONDecoder().decode([Case].self, from: data)
        XCTAssertGreaterThan(cases.count, 50)
        for item in cases {
            XCTAssertEqual(CommandParser.parse(item.text), try command(item.expected), "„\(item.text)“")
        }
    }

    func testDecomposedUmlauts() {
        XCTAssertEqual(CommandParser.parse("Foto in fu\u{0308}nf Sekunden"), .shoot(seconds: 5))
    }

    private func command(_ expected: Case.Expected?) throws -> VoiceCommand? {
        guard let expected else { return nil }
        switch expected.type {
        case "shoot": return .shoot(seconds: try XCTUnwrap(expected.seconds))
        case "outOfRange": return .outOfRange(seconds: try XCTUnwrap(expected.seconds))
        case "stop": return .stop
        case "unclear": return .unclear
        case "switchCamera": return .switchCamera
        default: throw NSError(domain: "Unbekannter Typ \(expected.type)", code: 1)
        }
    }
}
