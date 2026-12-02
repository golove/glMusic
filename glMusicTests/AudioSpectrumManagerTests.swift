import XCTest
@testable import glMusic

final class AudioSpectrumManagerTests: XCTestCase {

    override func tearDown() {
        AudioSpectrumManager.shared.reset()
        super.tearDown()
    }

    func testBeatImpulseSuppressesSteadyBackgroundAndRespondsToTransients() {
        let steady = AudioSpectrumManager.calculateBeatImpulse(
            raw: 0.40,
            avg: 0.40,
            peak: 0.80,
            multiplier: 1.35,
            minThreshold: 0.16,
            power: 1.8
        )
        XCTAssertEqual(steady, 0.0, accuracy: 0.0001)

        let transient = AudioSpectrumManager.calculateBeatImpulse(
            raw: 0.85,
            avg: 0.30,
            peak: 0.90,
            multiplier: 1.35,
            minThreshold: 0.16,
            power: 1.8
        )
        XCTAssertGreaterThan(transient, 0.5)
        XCTAssertLessThanOrEqual(transient, 1.0)
    }

    func testUpdateLevelsIgnoresNonFiniteValuesAndResetsCleanly() {
        let manager = AudioSpectrumManager.shared
        manager.reset()

        manager.updateLevels(rawBass: .infinity, rawMid: 0.5, rawTreble: 0.5)
        XCTAssertFalse(manager.isAudioActive)
        XCTAssertEqual(manager.currentLevels.bass, 0.0, accuracy: 0.0001)

        manager.updateLevels(rawBass: 0.2, rawMid: 0.2, rawTreble: 0.2)
        manager.updateLevels(rawBass: 0.9, rawMid: 0.8, rawTreble: 0.7)
        XCTAssertTrue(manager.isAudioActive)
        XCTAssertGreaterThan(manager.currentLevels.bass, 0.0)

        manager.reset()
        XCTAssertFalse(manager.isAudioActive)
        XCTAssertEqual(manager.currentLevels.bass, 0.0, accuracy: 0.0001)
        XCTAssertEqual(manager.currentLevels.mid, 0.0, accuracy: 0.0001)
        XCTAssertEqual(manager.currentLevels.treble, 0.0, accuracy: 0.0001)
        XCTAssertEqual(manager.peakBass, 0.20, accuracy: 0.0001)
        XCTAssertEqual(manager.peakMid, 0.20, accuracy: 0.0001)
        XCTAssertEqual(manager.peakTreble, 0.20, accuracy: 0.0001)
    }
}
