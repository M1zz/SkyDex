//
//  QAFixTests.swift
//  하늘색
//
//  QA(2026-12-16)에서 나온 버그가 다시 나지 않게 지킨다.
//

import SwiftData
import XCTest
@testable import SkyDex

final class QAFixTests: XCTestCase {

    /// 번역이 일부만 든 지역 언어(en-US 등)가 섞이면 iOS 가 그쪽을 골라 나머지가 한국어로 나온다.
    func testEveryLocalizationIsComplete() throws {
        func count(_ language: String) throws -> Int {
            let url = try XCTUnwrap(Bundle.main.url(forResource: "Localizable", withExtension: "strings",
                                                    subdirectory: nil, localization: language), language)
            return try XCTUnwrap(NSDictionary(contentsOf: url)).count
        }
        let english = try count("en")
        for language in Bundle.main.localizations where !["ko", "Base"].contains(language) {
            XCTAssertGreaterThan(try count(language), english * 9 / 10, "\(language) 번역이 일부만 들어 있다")
        }
        XCTAssertEqual(Bundle.preferredLocalizations(from: Bundle.main.localizations, forPreferences: ["en-US"]), ["en"])
    }

    /// 지운 하늘은 자동 저장을 기다리지 않고 그 자리에서 디스크에서도 사라진다.
    @MainActor
    func testRemovedSkyIsGoneFromDiskAtOnce() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "QAFixTests-\(UUID())")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let container = try ModelContainer(
            for: SkyEntry.self,
            configurations: ModelConfiguration(url: folder.appending(path: "sky.store"), cloudKitDatabase: .none))
        let context = container.mainContext
        context.autosaveEnabled = false
        let lab = Lab(l: 70, a: -5, b: -30)
        let entry = SkyEntry(capturedAt: Date(), rgb: RGB(lab), lab: lab, photoData: nil, thumbnailData: nil)
        context.insert(entry)
        try context.save()

        SkyEntry.remove([entry], in: context)

        XCTAssertEqual(try ModelContext(container).fetchCount(FetchDescriptor<SkyEntry>()), 0)
    }

    /// 설정에서 iCloud 보관을 끈 사람의 하늘은 iCloud 로 올라가지 않는다.
    func testCloudSwitchOffReallyStopsSyncing() {
        XCTAssertNil(SkyDexApp.localConfiguration(turnedOff: true).cloudKitContainerIdentifier)
    }
}
