import Flutter
import UIKit
import XCTest

class RunnerTests: XCTestCase {
  func testDisplayNameIsConfigured() {
    let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
    XCTAssertFalse(name?.isEmpty ?? true)
  }
}
