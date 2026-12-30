import XCTest
@testable import EchoShotCore

@MainActor
private final class FakeCamera: PhotoCamera {
    var captures = 0
    var switches = 0
    var error: Error?
    func capture() async throws {
        if let error { throw error }
        captures += 1
    }
    func switchCamera() { switches += 1 }
}

@MainActor
private final class FakeCues: CountdownCues {
    var values: [Int] = []
    func countdown(remaining: Int) { values.append(remaining) }
}

@MainActor
final class ShotControllerTests: XCTestCase {
    private let camera = FakeCamera()
    private let cues = FakeCues()
    private lazy var controller = ShotController(camera: camera, cues: cues)

    func testCountdownThenCapture() async {
        await controller.handle(.shoot(seconds: 3), now: 100)
        for step in 1...29 { await controller.tick(now: 100 + Double(step) / 10) }
        XCTAssertEqual(camera.captures, 0)
        await controller.tick(now: 103)
        XCTAssertEqual(camera.captures, 1)
        XCTAssertEqual(cues.values, [3, 2, 1])
        XCTAssertEqual(controller.phase, .idle)
        XCTAssertEqual(controller.shotCount, 1)
        await controller.tick(now: 110)
        XCTAssertEqual(camera.captures, 1)
    }

    func testImmediateShot() async {
        await controller.handle(.shoot(seconds: 0), now: 0)
        XCTAssertEqual(camera.captures, 1)
        XCTAssertEqual(cues.values, [])
    }

    func testStopCancelsCountdown() async {
        await controller.handle(.shoot(seconds: 5), now: 0)
        await controller.handle(.stop, now: 2)
        await controller.tick(now: 10)
        XCTAssertEqual(camera.captures, 0)
        XCTAssertEqual(controller.phase, .idle)
    }

    func testNewCommandReplacesCountdown() async {
        await controller.handle(.shoot(seconds: 3), now: 0)
        await controller.handle(.shoot(seconds: 10), now: 2)
        await controller.tick(now: 4)
        XCTAssertEqual(camera.captures, 0)
        await controller.tick(now: 12)
        XCTAssertEqual(camera.captures, 1)
    }

    func testFailedCaptureIsReportedAndNotCounted() async {
        camera.error = NSError(domain: "x", code: 1, userInfo: [NSLocalizedDescriptionKey: "Speicher voll"])
        await controller.handle(.shoot(seconds: 0), now: 0)
        XCTAssertEqual(controller.shotCount, 0)
        XCTAssertTrue(controller.message.contains("Speicher voll"))
        XCTAssertEqual(controller.phase, .idle)
    }

    func testUnclearDurationNeverShoots() async {
        await controller.handle(.unclear, now: 0)
        await controller.handle(.outOfRange(seconds: 120), now: 0)
        XCTAssertEqual(camera.captures, 0)
    }

    func testSwitchCamera() async {
        await controller.handle(.switchCamera, now: 0)
        XCTAssertEqual(camera.switches, 1)
    }
}
