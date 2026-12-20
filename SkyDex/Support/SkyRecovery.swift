//
//  SkyRecovery.swift
//  하늘색
//
//  새 폰 · 다시 깐 기기에서 모은 하늘을 되찾는 길. 무료다.
//
//    ① 금고(LeeoVault)가 하루 한 번 올린 iCloud 백업 — 통째로 되돌린다.
//    ② 예전에 동기화하던 하늘(`SkyDexApp.cloudContainer`) — 백업이 없을 때.
//       다음 실행만 동기화하며 열어 받아 오고, 다 받으면 다시 이 기기에만 둔다.
//
//  빈 새 설치에서 처음 켰을 때 한 번 찾아 묻는다. 저장소는 앱이 켜질 때 열리므로 둘 다 다시 열어야 끝난다.
//  ⚠️ 새 설치도 그날부터 (빈) 백업을 올리고 iCloud 칸은 세 개뿐이다. 먼저 묻지 않으면 며칠 뒤 옛 백업이 밀려난다.
//

import CloudKit
import LeeoKit
import SwiftUI

@MainActor
@Observable
final class SkyRecovery {

    static let shared = SkyRecovery()

    enum Source { case backup(LeeoVaultCloudBackup), synced }

    /// 되찾을 것. 있으면 묻는다.
    private(set) var found: Source?
    /// 고른 뒤에 알릴 말.
    var result: String?

    /// 새로 깐 때. 되찾을 것을 찾았거나 없다고 확인하면 지운다.
    nonisolated private static let sinceKey = "skydex.recover.since"

    nonisolated static func expect(now: Date = Date()) {
        UserDefaults.standard.set(now, forKey: sinceKey)
    }

    /// 새로 깔기 전에 뜬 백업인가. 이 설치가 처음 켜며 뜬 빈 백업은 되찾을 것이 아니다.
    nonisolated static func isFromBefore(_ backup: Date, installed: Date) -> Bool {
        backup < installed.addingTimeInterval(-60)
    }

    /// 새로 깐 기기에서만 찾는다. iCloud 에 닿지 못했으면 다음에 켤 때 다시 찾는다.
    func look(isEmpty: Bool) async {
        guard LeeoVault.isStarted,
              let since = UserDefaults.standard.object(forKey: Self.sinceKey) as? Date else { return }
        guard isEmpty else { return settle() }
        do {
            // 새것부터 온다.
            if let backup = try await LeeoVault.cloudBackups()
                .first(where: { Self.isFromBefore($0.createdAt, installed: since) }) {
                found = .backup(backup)
            } else if try await Self.cloudHasSkies() {
                found = .synced
            } else {
                settle()
            }
        } catch {
            print("되찾을 하늘을 아직 확인하지 못함: \(error)")
        }
    }

    func decline() {
        found = nil
        settle()
    }

    func recover() async {
        guard let source = found else { return }
        found = nil
        do {
            switch source {
            case .backup(let backup): try LeeoVault.stageRestore(try await LeeoVault.download(backup))
            case .synced: SkyDexApp.pullOnNextLaunch()
            }
            settle()
            result = String(localized: "앱을 닫았다가 다시 열면 하늘이 돌아와요.")
        } catch {
            result = String(localized: "지금은 되찾지 못했어요. 다음에 앱을 열 때 다시 물어볼게요.")
        }
    }

    private func settle() { UserDefaults.standard.removeObject(forKey: Self.sinceKey) }

    /// 예전에 동기화한 하늘이 이 Apple 계정의 iCloud 에 남아 있는가. 사진은 받지 않고 있는지만 본다.
    static func cloudHasSkies() async throws -> Bool {
        guard LeeoVault.isStarted else { return false }
        let name = SkyDexApp.cloudContainer
        return try await Task.detached(priority: .utility) {
            let container = CKContainer(identifier: name)
            guard try await container.accountStatus() == .available else { throw CKError(.notAuthenticated) }
            // SwiftData 가 쓰는 정해진 자리. 한 번도 동기화하지 않은 계정에는 없다.
            let zone = CKRecordZone.ID(zoneName: "com.apple.coredata.cloudkit.zone")
            var token: CKServerChangeToken?
            do {
                while true {
                    let page = try await container.privateCloudDatabase
                        .recordZoneChanges(inZoneWith: zone, since: token, desiredKeys: [])
                    let records = page.modificationResultsByID.values.compactMap { try? $0.get().record }
                    if records.contains(where: { $0.recordType == "CD_SkyEntry" }) { return true }
                    guard page.moreComing else { return false }
                    token = page.changeToken
                }
            } catch let error as CKError where error.code == .zoneNotFound || error.code == .userDeletedZone {
                return false
            }
        }.value
    }
}

extension View {
    /// 되찾을 하늘이 있으면 묻는다. 지금 맨 위에 선 화면에서만(`isActive`).
    func skyRecoveryPrompt(isActive: Bool) -> some View { modifier(SkyRecoveryPrompt(isActive: isActive)) }
}

private struct SkyRecoveryPrompt: ViewModifier {
    let isActive: Bool
    @State private var recovery = SkyRecovery.shared

    func body(content: Content) -> some View {
        content
            .alert("iCloud에 전에 쓰던 하늘이 있어요",
                   isPresented: Binding { isActive && recovery.found != nil } set: { _ in }) {
                Button("되찾기") { Task { await recovery.recover() } }
                Button("나중에", role: .cancel) { recovery.decline() }
            } message: {
                Text("이 기기로 되찾을까요? 나중에 설정에서도 할 수 있어요.")
            }
            .alert(recovery.result ?? "",
                   isPresented: Binding { isActive && recovery.result != nil } set: { if !$0 { recovery.result = nil } }) {}
    }
}
