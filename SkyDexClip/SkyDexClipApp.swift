//
//  SkyDexClipApp.swift
//  SkyDexClip
//
//  친구가 보낸 링크를 누르면 앱 없이 열린다. 친구의 하늘색 카드를 보고, 지금 내 하늘을 찍어 색을 뽑아 돌려준다.
//  사진은 색을 뽑는 데만 쓰고 남기지 않는다. 받은 카드는 담아 두었다가 앱을 받으면 그대로 뜬다 (→ ClipInvite.swift).
//

import StoreKit
import SwiftUI
import UIKit

@main
struct SkyDexClipApp: App {
    @State private var invite: ClipInvite?

    var body: some Scene {
        WindowGroup {
            ClipView(invite: invite)
                .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { open($0.webpageURL) }
                .onOpenURL { open($0) }
                #if DEBUG
                // 시뮬레이터 확인용: simctl 로 띄우면 링크가 활동으로 오지 않아 환경 변수에서 읽는다.
                .task { if invite == nil { open(ProcessInfo.processInfo.environment["_XCAppClipURL"].flatMap(URL.init(string:))) } }
                #endif
        }
    }

    private func open(_ url: URL?) {
        guard let found = ClipInvite(url: url) else { return }
        invite = found
        found.keepForApp()
    }
}

struct ClipView: View {
    let invite: ClipInvite?
    @State private var mine: ClipInvite?
    @State private var showsCamera = false
    @State private var showsStore = false

    private let canShoot = UIImagePickerController.isSourceTypeAvailable(.camera)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let invite {
                    Text("친구가 보낸 하늘").font(.title2.bold())
                    SkyCardView(invite: invite)
                }
                if let mine {
                    Text("지금 내 하늘").font(.title2.bold()).padding(.top, 8)
                    SkyCardView(invite: mine)
                } else if invite == nil {
                    Text("오늘의 하늘색을 모아요").font(.title2.bold())
                    Text("하늘을 찍으면 그 색을 뽑아 카드로 만들어요").foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: 520, alignment: .leading)
            .padding(20)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 10) {
                if let mine {
                    ShareLink(item: mine.url, message: Text("지금 내 하늘이에요")) {
                        Label("내 하늘 보내기", systemImage: "paperplane.fill").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                } else if canShoot {
                    Button { showsCamera = true } label: {
                        Label("내 하늘 찍기", systemImage: "camera.fill").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                }
                Button { showsStore = true } label: {
                    Label("전체 앱 받기", systemImage: "arrow.down.circle.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
            .controlSize(.large)
            .fontWeight(.semibold)
            .frame(maxWidth: 520)
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
        }
        .tint(Color("SkyClear"))
        .fullScreenCover(isPresented: $showsCamera) {
            CameraPicker { image in
                let color = SkyColorExtractor.skyColor(from: image)
                mine = ClipInvite(hex: color.rgb.hex, capturedAt: .now)
            }
            .ignoresSafeArea()
        }
        .appStoreOverlay(isPresented: $showsStore) { SKOverlay.AppClipConfiguration(position: .bottom) }
    }
}

/// 시스템 카메라 한 장. 앱의 정사각형 카메라(미리보기에 색 입히기)는 앱 클립에 넣기엔 커서, 찍는 일만 한다.
struct CameraPicker: UIViewControllerRepresentable {
    let picked: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage { parent.picked(image) }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
    }
}
