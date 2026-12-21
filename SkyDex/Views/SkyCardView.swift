//
//  SkyCardView.swift
//  SkyDex · SkyDexClip
//
//  링크로 받은 하늘색 한 장 — 색을 가득 채우고, 말로 한 이름 · 시각 · 동네를 얹는다 (→ ClipInvite.swift).
//  앱 클립의 첫 화면에 쓰고, 앱이 깔려 있으면 앱이 시트로 띄운다. 저장소 · 사진을 쓰지 않는다.
//

import SwiftUI

struct SkyCardView: View {
    let invite: ClipInvite

    var body: some View {
        let lab = Lab(invite.rgb)
        let ink: Color = lab.l > 62 ? .black.opacity(0.78) : .white
        VStack(alignment: .leading, spacing: 6) {
            Spacer(minLength: 0)
            Text(SkySimiles.nearest(to: lab).simile.name)
                .font(.title2.weight(.semibold))
            Text(invite.capturedAt, format: .dateTime.month().day().hour().minute())
                .font(.headline.monospacedDigit())
            HStack(spacing: 6) {
                if let place = invite.place {
                    Label { Text(verbatim: place) } icon: { Image(systemName: "location.fill") }
                }
                Text(verbatim: invite.hex).monospaced()
            }
            .font(.footnote)
            .opacity(0.8)
        }
        .foregroundStyle(ink)
        .padding(22)
        .frame(maxWidth: .infinity, minHeight: 320, alignment: .bottomLeading)
        .background(
            LinearGradient(colors: [Color(RGB(r: invite.rgb.r * 0.9 + 0.1, g: invite.rgb.g * 0.9 + 0.1, b: invite.rgb.b * 0.9 + 0.1)),
                                    Color(invite.rgb)],
                           startPoint: .top, endPoint: .bottom),
            in: RoundedRectangle(cornerRadius: 28, style: .continuous)
        )
        .accessibilityElement(children: .combine)
    }
}
