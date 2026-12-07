//
//  StoreLocationTests.swift
//  하늘색
//
//  기록 파일을 앱 그룹에서 앱 폴더로 한 번만 복사한다 — 사진(외부 저장)까지, 옛 파일은 남기고.
//

import SwiftData
import XCTest
@testable import SkyDex

final class StoreLocationTests: XCTestCase {

    private let fm = FileManager.default
    private var root: URL!
    private var defaults: UserDefaults!
    private var suite: String!

    override func setUpWithError() throws {
        root = fm.temporaryDirectory.appending(path: "StoreLocationTests-\(UUID())")
        suite = "StoreLocationTests-\(UUID())"
        defaults = UserDefaults(suiteName: suite)
    }

    override func tearDownWithError() throws {
        try? fm.removeItem(at: root)
        defaults.removePersistentDomain(forName: suite)
    }

    private var old: URL { root.appending(path: "group/Library/Application Support/default.store") }
    private var new: URL { root.appending(path: "app/Library/Application Support/default.store") }

    private func container(at url: URL) throws -> ModelContainer {
        try ModelContainer(for: SkyEntry.self,
                           configurations: ModelConfiguration(url: url, cloudKitDatabase: .none))
    }

    private func entry(note: String, photo: Data?) -> SkyEntry {
        let lab = Lab(l: 70, a: -5, b: -30)
        return SkyEntry(capturedAt: Date(), rgb: RGB(lab), lab: lab,
                        photoData: photo, thumbnailData: nil, note: note)
    }

    func testOldStoreIsCopiedAndOpensAtNewURL() throws {
        try fm.createDirectory(at: old.deletingLastPathComponent(), withIntermediateDirectories: true)
        let photo = Data(repeating: 7, count: 512 * 1024)   // 외부 저장으로 빠질 만큼 크게
        do {
            let context = ModelContext(try container(at: old))
            context.insert(entry(note: "옛 하늘", photo: photo))
            try context.save()
        }

        let url = StoreLocation.resolve(old: old, new: new, defaults: defaults)

        XCTAssertEqual(url, new)
        XCTAssertTrue(fm.fileExists(atPath: old.path), "옛 파일은 백업으로 남는다")
        let rows = try ModelContext(try container(at: url)).fetch(FetchDescriptor<SkyEntry>())
        XCTAssertEqual(rows.map(\.note), ["옛 하늘"])
        XCTAssertEqual(rows.first?.photoData, photo, "외부 저장된 사진도 따라온다")
    }

    func testNoOldStoreOpensFreshStoreAtNewURL() throws {
        let url = StoreLocation.resolve(old: old, new: new, defaults: defaults)

        XCTAssertEqual(url, new)
        XCTAssertTrue(defaults.bool(forKey: StoreLocation.movedKey))
        XCTAssertTrue(try ModelContext(try container(at: url)).fetch(FetchDescriptor<SkyEntry>()).isEmpty)
        XCTAssertTrue(fm.fileExists(atPath: new.path))
    }

    func testSecondRunDoesNotCopyAgain() throws {
        try fm.createDirectory(at: old.deletingLastPathComponent(), withIntermediateDirectories: true)
        do {
            let context = ModelContext(try container(at: old))
            context.insert(entry(note: "옛 하늘", photo: nil))
            try context.save()
        }
        _ = StoreLocation.resolve(old: old, new: new, defaults: defaults)
        try fm.removeItem(at: new)   // 다시 복사하면 이 파일이 돌아온다

        let url = StoreLocation.resolve(old: old, new: new, defaults: defaults)

        XCTAssertEqual(url, new)
        XCTAssertFalse(fm.fileExists(atPath: new.path))
    }
}
