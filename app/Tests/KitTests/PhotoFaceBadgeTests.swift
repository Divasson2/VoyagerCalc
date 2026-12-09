// SPDX-License-Identifier: MIT
// Copyright (c) 2026 José González Divassón
//
// 0.7.9: the 12/15/16 model badge on the photo faces is a click area of its own: it lies inside the image and
// overlaps no key's click area, so a click there never presses a key. Also the order the badge cycles the models in.

import XCTest
#if canImport(VoyagerKit)
@testable import VoyagerKit
#endif

final class PhotoFaceBadgeTests: XCTestCase {
    func testBadgeIsInsideTheImageAndOverlapsNoKey() throws {
        for face in [PhotoFace.hp12c, .hp15c, .hp16c] {
            let b = try XCTUnwrap(face.badge, face.emptyLCDImageName)
            XCTAssertTrue(b.minX >= 0 && b.minY >= 0 && b.maxX <= 1 && b.maxY <= 1, "\(face.emptyLCDImageName) \(b)")
            XCTAssertTrue(b.width > 0.03 && b.height > 0.05, "\(face.emptyLCDImageName) \(b)")
            for code in face.keys.keys.sorted() {
                if let h = face.hitRect(code) { XCTAssertFalse(h.intersects(b), "\(face.emptyLCDImageName): key \(code) area \(h) meets the badge \(b)") }
            }
            // every sampled point of the badge is no key at all
            for i in 0...10 { for j in 0...10 {
                let p = CGPoint(x: b.minX + b.width * CGFloat(i) / 10, y: b.minY + b.height * CGFloat(j) / 10)
                XCTAssertNil(face.key(at: p), "\(face.emptyLCDImageName) \(p)")
            } }
        }
    }
}
