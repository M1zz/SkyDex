//
//  SkyDevelopTests.swift
//  하늘색
//
//  셔터 · 앨범 · 단축어가 같은 길(SkyImage.develop)로 하늘을 만든다.
//  단축어로 넘어온 파일이 그림이 아니면 사진이 없어야 한다 — 그래야 인텐트가 회색 하늘을 모으지 않고 거절한다.
//

import XCTest
import UIKit
@testable import SkyDex

final class SkyDevelopTests: XCTestCase {

    func testDevelopsAPhotoIntoPhotoThumbnailAndColour() throws {
        let blue = UIGraphicsImageRenderer(size: CGSize(width: 400, height: 300)).image { context in
            UIColor(red: 0.35, green: 0.6, blue: 0.95, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 0, width: 400, height: 300))
        }
        let data = try XCTUnwrap(blue.jpegData(compressionQuality: 0.9))

        let developed = SkyImage.develop(data)

        XCTAssertNotNil(developed.photo)
        XCTAssertNotNil(developed.thumbnail)
        XCTAssertGreaterThan(developed.rgb.b, developed.rgb.r, "a blue sky should come out blue")
    }

    func testNotAnImageHasNoPhoto() {
        let developed = SkyImage.develop(Data("not a picture".utf8))
        XCTAssertNil(developed.photo)
        XCTAssertNil(developed.thumbnail)
    }
}
