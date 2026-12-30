import XCTest
@testable import EchoShotCore

final class CommandGateTests: XCTestCase {
    func testGrowingNumberDoesNotFireEarly() {
        var gate = CommandGate()
        XCTAssertNil(gate.feed("Foto", isFinal: false, now: 0))
        XCTAssertNil(gate.feed("Foto in fünf", isFinal: false, now: 0.4))
        XCTAssertNil(gate.feed("Foto in fünfzehn", isFinal: false, now: 0.7))
        XCTAssertNil(gate.feed("Foto in fünfzehn Sekunden", isFinal: false, now: 1.0))
        XCTAssertNil(gate.tick(now: 1.5))
        XCTAssertEqual(gate.tick(now: 1.8), .shoot(seconds: 15))
        XCTAssertNil(gate.tick(now: 5), "Befehl darf nur einmal ausgelöst werden")
    }

    func testStopFiresImmediately() {
        var gate = CommandGate()
        XCTAssertEqual(gate.feed("stopp", isFinal: false, now: 0), .stop)
    }

    func testFinalResultFiresImmediately() {
        var gate = CommandGate()
        XCTAssertEqual(gate.feed("Foto in 5 Sekunden", isFinal: true, now: 0), .shoot(seconds: 5))
    }

    func testRepeatedPartialKeepsOriginalStart() {
        var gate = CommandGate()
        XCTAssertNil(gate.feed("Mach ein Foto", isFinal: false, now: 0))
        XCTAssertNil(gate.feed("Mach ein Foto", isFinal: false, now: 0.6))
        XCTAssertEqual(gate.feed("Mach ein Foto", isFinal: false, now: 1.1), .shoot(seconds: 0))
    }

    func testCorrectionWithdrawsPendingCommand() {
        var gate = CommandGate()
        XCTAssertNil(gate.feed("Foto", isFinal: false, now: 0))
        XCTAssertNil(gate.feed("Foto ist schön geworden", isFinal: false, now: 0.5))
        XCTAssertNil(gate.tick(now: 5))
    }
}
