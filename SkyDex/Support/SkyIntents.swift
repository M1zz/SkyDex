//
//  SkyIntents.swift
//  SkyDex
//
//  "하늘색으로 하늘 찍어줘" — 하늘이 좋을 때 앱을 찾을 새 없이 카메라를 바로 연다.
//  "하늘색 오늘 하늘 무슨 색이었어" — 앱을 열지 않고 가장 최근 하늘의 색 이름을 말하고 사진(파일)을 돌려준다.
//  단축어 '사진을 하늘로 모으기' — 다른 앱이 넘긴 사진을 앨범에서 고른 것과 같은 길로 모은다(찍기 · 고르기는 무료).
//  동작 버튼 · 카메라 컨트롤(CameraCaptureIntent), 제어 센터 단추(위젯 확장)도 같은 카메라를 연다.
//  모은 하늘은 Spotlight · Siri 가 찾는다 — 적어 둔 한 줄과 하늘 빛깔(분홍 · 노랑 …)로. 누르면 그 하늘 카드가 열린다.
//  색인(IndexedEntity)은 iOS 18 부터라 그 부분만 나눠 둔다.
//

import AppIntents
import CoreSpotlight
import Foundation
import LeeoKit
import SwiftData
import UniformTypeIdentifiers

@MainActor @Observable
final class SkyRouter {
    static let shared = SkyRouter()
    /// 늘어날 때마다 첫 화면이 카메라를 연다.
    var cameraRequest = 0
    /// 열어 달라는 하늘(uuid). 첫 화면이 그 하늘 카드를 열고 비운다.
    var entryRequest: UUID?
}

struct CaptureSkyIntent: AppIntent {
    static let title = LocalizedStringResource("하늘 찍기", comment: "Siri: open the camera to capture the sky")
    static let description = IntentDescription(
        LocalizedStringResource("카메라를 바로 열어 지금 하늘을 찍습니다.", comment: "Siri: capture sky description")
    )
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        SkyRouter.shared.cameraRequest &+= 1
        return .result()
    }
}

// MARK: - 모은 하늘

struct SkyEntity: AppEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(
        name: LocalizedStringResource("하늘", comment: "Siri/Spotlight: one collected sky photo")
    )
    static let defaultQuery = SkyQuery()

    let id: UUID
    let note: String
    /// 하늘 빛깔 이름(분홍, 옅은 파랑 …), 읽는 사람의 언어로.
    let color: String
    let capturedAt: Date
    let thumbnail: Data?

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(note.isEmpty ? color : note)",
            subtitle: "\(capturedAt.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened, locale: SkyLocale.current, calendar: SkyLocale.calendar)))",
            image: thumbnail.map { .init(data: $0) }
        )
    }

    init(_ entry: SkyEntry) {
        id = entry.uuid
        note = entry.note
        color = SkyFamily.of(entry.lab).title
        capturedAt = entry.capturedAt
        thumbnail = entry.thumbnailData
    }
}

@available(iOS 18.0, *)
extension SkyEntity: IndexedEntity {
    var attributeSet: CSSearchableItemAttributeSet {
        let set = defaultAttributeSet
        set.textContent = note
        set.keywords = [color]
        set.thumbnailData = thumbnail
        set.contentCreationDate = capturedAt
        return set
    }
}

struct SkyQuery: EntityStringQuery {
    @Dependency private var container: ModelContainer

    func entities(for identifiers: [UUID]) async throws -> [SkyEntity] {
        let wanted = Set(identifiers)
        return SkyLibrary.entries(in: container).filter { wanted.contains($0.uuid) }.map(SkyEntity.init)
    }

    func entities(matching string: String) async throws -> [SkyEntity] {
        SkyLibrary.search(string, in: container)
    }

    /// 가장 최근에 찍은 하늘부터.
    func suggestedEntities() async throws -> [SkyEntity] {
        SkyLibrary.entries(in: container).prefix(20).map(SkyEntity.init)
    }
}

/// 하늘 카드를 연다. Spotlight · Siri 결과를 누르면 여기로 온다.
struct OpenSkyIntent: OpenIntent {
    static let title = LocalizedStringResource("하늘 열기", comment: "Siri/Spotlight: open a collected sky")
    static let description = IntentDescription(
        LocalizedStringResource("모아 둔 하늘 사진 한 장을 카드로 엽니다.", comment: "Siri: open sky description")
    )

    @Parameter(title: LocalizedStringResource("하늘", comment: "Siri/Spotlight: one collected sky photo"),
               description: LocalizedStringResource("열어 볼 하늘", comment: "Siri: sky parameter description"))
    var target: SkyEntity

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult {
        SkyRouter.shared.entryRequest = target.id
        return .result()
    }
}

enum SkyLibrary {
    /// 최근에 찍은 것부터.
    static func entries(in container: ModelContainer) -> [SkyEntry] {
        let descriptor = FetchDescriptor<SkyEntry>(sortBy: [SortDescriptor(\.capturedAt, order: .reverse)])
        return (try? ModelContext(container).fetch(descriptor)) ?? []
    }

    /// 적어 둔 한 줄과 하늘 빛깔 이름에서 찾는다(대소문자 · 악센트 무시).
    static func search(_ raw: String, in container: ModelContainer) -> [SkyEntity] {
        let query = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return [] }
        func matches(_ s: String) -> Bool { s.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
        return entries(in: container).map(SkyEntity.init).filter { matches($0.note) || matches($0.color) }
    }

    /// Spotlight 에 싣는 하늘을 지금 것에 맞춘다. 앱을 열 때와 뒤로 보낼 때 부른다.
    static func reindex(_ container: ModelContainer) async {
        guard #available(iOS 18.0, *) else { return }
        let index = CSSearchableIndex.default()
        try? await index.deleteAppEntities(ofType: SkyEntity.self)
        try? await index.indexAppEntities(entries(in: container).map(SkyEntity.init))
    }
}

// MARK: - 가장 최근 하늘 · 사진을 하늘로

enum SkyIntentError: Error, CustomLocalizedStringResourceConvertible {
    case noSky
    case notAnImage
    case cannotSave

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .noSky: LocalizedStringResource("아직 모은 하늘이 없어요.", comment: "Siri: no sky collected yet")
        case .notAnImage: LocalizedStringResource("사진을 읽지 못했어요.", comment: "Siri: the passed file is not a readable image")
        case .cannotSave: LocalizedStringResource("하늘을 담지 못했어요. 다시 시도해 주세요.", comment: "Siri: failed to save the sky")
        }
    }
}

extension SkyEntry {
    /// 이 하늘을 닮은 말(살얼음색 · 홍시색 …), 읽는 사람의 언어로.
    var simileName: String { SkySimiles.nearest(to: lab).simile.name }
}

/// "하늘색 오늘 하늘 무슨 색이었어" — 가장 최근에 모은 하늘의 색 이름을 말하고, 사진을 파일로 돌려준다.
struct LatestSkyIntent: AppIntent {
    static let title = LocalizedStringResource("가장 최근 하늘", comment: "Siri: tell the colour of the most recent sky")
    static let description = IntentDescription(
        LocalizedStringResource("가장 최근에 모은 하늘의 색 이름을 알려 주고, 그 사진을 다음 동작에 넘깁니다.", comment: "Siri: latest sky description")
    )

    @Dependency private var container: ModelContainer

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<IntentFile> & ProvidesDialog {
        guard let entry = SkyLibrary.entries(in: container).first,
              let data = entry.photoData ?? entry.thumbnailData else { throw SkyIntentError.noSky }
        let when = entry.capturedAt.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened, locale: SkyLocale.current, calendar: SkyLocale.calendar))
        let file = IntentFile(data: data, filename: "\(entry.simileName).jpg", type: .jpeg)
        return .result(value: file, dialog: IntentDialog(LocalizedStringResource(
            "가장 최근 하늘은 ‘\(entry.simileName)’이에요. \(when)에 모았어요.",
            comment: "Siri: latest sky. Arguments: colour simile name (e.g. 'swimming-pool tile'), date and time")))
    }
}

/// 단축어 '사진을 하늘로 모으기' — 다른 앱이 넘긴 사진을 앨범에서 고른 것과 같은 길로 모은다.
/// 앱이 화면에 쓰는 것과 같은 저장소(mainContext)에 넣어 화면과 어긋나지 않는다.
struct AddSkyPhotoIntent: AppIntent {
    static let title = LocalizedStringResource("사진을 하늘로 모으기", comment: "Shortcuts: add a photo as a collected sky")
    static let description = IntentDescription(
        LocalizedStringResource("넘겨받은 사진의 하늘색을 읽어 판에 모읍니다. 한 마디를 함께 남길 수 있어요.", comment: "Shortcuts: add sky photo description")
    )

    /// 그림이 아닌 파일은 읽지 못해 걸러진다 (iOS 17 은 형식 제한을 걸 수 없다).
    @Parameter(title: LocalizedStringResource("사진", comment: "Shortcuts: photo parameter"),
               requestValueDialog: IntentDialog(LocalizedStringResource("어떤 사진을 모을까요?", comment: "Shortcuts: ask which photo")))
    var photo: IntentFile

    @Parameter(title: LocalizedStringResource("한 마디", comment: "Shortcuts: a one-line note on the sky"))
    var note: String?

    @Dependency private var container: ModelContainer

    static var parameterSummary: some ParameterSummary {
        Summary("\(\.$photo)을 하늘로 모으기") {
            \.$note
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<SkyEntity> & ProvidesDialog {
        let data = photo.data
        let developed = await Task.detached(priority: .userInitiated) { SkyImage.develop(data) }.value
        guard developed.photo != nil else { throw SkyIntentError.notAnImage }

        let entry = SkyEntry(capturedAt: .now, rgb: developed.rgb, lab: developed.lab,
                             photoData: developed.photo, thumbnailData: developed.thumbnail,
                             note: note?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "")
        let context = container.mainContext
        context.insert(entry)
        do {
            try context.save()
        } catch {
            context.delete(entry)
            throw SkyIntentError.cannotSave
        }
        LeeoAnalyticsCenter.track(.custom(name: "sky_saved", parameters: [:]))
        return .result(value: SkyEntity(entry), dialog: IntentDialog(LocalizedStringResource(
            "‘\(entry.simileName)’ 하늘을 모았어요.", comment: "Siri: sky saved. Argument is the colour simile name")))
    }
}

// MARK: - 카메라 자리

/// 시스템이 '카메라 앱' 으로 부르는 자리(동작 버튼 · 카메라 컨트롤)에 하늘 카메라를 알린다.
/// 단축어 목록에는 위 '하늘 찍기' 하나만 보이게 숨긴다.
/// Apple 의 카메라 스키마(.camera.startCapture)는 촬영 모드 · 렌즈를 받아야 해서 맞지 않아 쓰지 않는다.
@available(iOS 18.0, *)
struct StartSkyCaptureIntent: CameraCaptureIntent {
    static let title = LocalizedStringResource("하늘 찍기", comment: "Siri: open the camera to capture the sky")
    static let isDiscoverable = false

    @MainActor
    func perform() async throws -> some IntentResult {
        SkyRouter.shared.cameraRequest &+= 1
        return .result()
    }
}

// MARK: - Siri 문구

struct SkyDexShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: CaptureSkyIntent(),
            phrases: ["Take a photo of the sky with \(.applicationName)", "Capture the sky with \(.applicationName)", "\(.applicationName) camera"],
            shortTitle: "Capture the Sky",
            systemImageName: "camera"
        )
        AppShortcut(
            intent: LatestSkyIntent(),
            phrases: [
                "Show me the last sky I captured in \(.applicationName)",
                "What color was the sky in \(.applicationName)",
                "Show my latest sky in \(.applicationName)"
            ],
            shortTitle: "Latest Sky",
            systemImageName: "cloud.sun"
        )
        AppShortcut(
            intent: AddSkyPhotoIntent(),
            phrases: [
                "Turn a photo into a sky in \(.applicationName)",
                "Add a photo to \(.applicationName)"
            ],
            shortTitle: "Add a Photo",
            systemImageName: "photo.badge.plus"
        )
    }
}
