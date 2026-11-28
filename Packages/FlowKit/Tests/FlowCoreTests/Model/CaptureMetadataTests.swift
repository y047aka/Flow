import XCTest
@testable import FlowCore

final class CameraIdentityTests: XCTestCase {
    func testIdentityPrefersSerialNumber() {
        XCTAssertEqual(CaptureMetadata(cameraMake: "Maker", cameraModel: "X1", cameraSerialNumber: " 123 ").cameraIdentity,
                       .body(make: "Maker", model: "X1", serialNumber: "123"))
        XCTAssertEqual(CaptureMetadata(cameraMake: "Maker", cameraModel: "X1", cameraSerialNumber: "").cameraIdentity,
                       .model(make: "Maker", model: "X1"))
        XCTAssertNil(CaptureMetadata().cameraIdentity)
    }
}
