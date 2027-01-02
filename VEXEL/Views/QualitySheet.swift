import SwiftUI

/// The quality picker for a download: every height the video really offers,
/// with a size estimate, so the choice is made before anything is fetched.
struct QualitySheet: View {
    let videoID: String
    let info: PipedStreamInfo
    var onPick: (DownloadOption) -> Void
    var onCancel: () -> Void

    @ObservedObject private var loc = Loc.shared
    private var options: [DownloadOption] { DownloadManager.options(for: info) }

    var body: some View {
        VStack(spacing: 0) {
            header
            if options.isEmpty {
                Text(TR("مفيش صيغة قابلة للتنزيل للفيديو ده"))
                    .font(NX.ar(13))
                    .foregroundStyle(NX.text3)
                    .padding(.vertical, 30)
            } else {
                ScrollView {
                    VStack(spacing: 2) {
                        ForEach(options) { option in
                            row(option)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.top, 4)
                    .padding(.bottom, 12)
                }
                .scrollIndicators(.hidden)
                .frame(maxHeight: .infinity)
            }
            Button(action: onCancel) {
                Text(TR("إلغاء"))
                    .font(NX.ar(13.5, .semibold))
                    .foregroundStyle(NX.text2)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.white.opacity(0.06)))
            }
            .buttonStyle(Pressable(scale: 0.98))
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 18)
        }
        .background(AmbientBackground())
        .environment(\.layoutDirection, loc.layout)
        .presentationDetents([.height(sheetHeight)])
        .presentationDragIndicator(.visible)
    }

    /// The sheet is only as tall as its content: header, one row per quality
    /// and the Cancel button, so no empty gap ever opens below the last row.
    private var sheetHeight: CGFloat {
        let rows = CGFloat(max(1, options.count))
        let rowsHeight = rows * 54 + (rows - 1) * 2
        let chrome: CGFloat = 54      // header
            + 16                      // list top + bottom padding
            + 72                      // cancel button and its padding
            + 4                       // a hair of slack so no row is clipped
        return min(rowsHeight + chrome, 640)
    }

    private var header: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(NX.accent.opacity(0.16))
                NXIcon(name: "download", size: 15, color: NX.accent)
            }
            .frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(TR("تنزيل الفيديو"))
                    .font(NX.ar(14.5, .semibold))
                    .foregroundStyle(NX.text)
                Text(TR("اختار الجودة · الحجم تقريبي"))
                    .font(NX.ar(11))
                    .foregroundStyle(NX.text3)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, NX.hpad)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }

    private func row(_ option: DownloadOption) -> some View {
        Button {
            onPick(option)
        } label: {
            HStack(spacing: 12) {
                RemoteImage(url: thumbURL, radius: 8)
                    .frame(width: 64, height: 36)
                    .clipped()
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.12), lineWidth: 1))

                VStack(alignment: .leading, spacing: 2) {
                    Text(option.label)
                        .font(NX.ar(13.5, .semibold))
                        .foregroundStyle(NX.text)
                    Text(option.muxed != nil ? TR("ملف واحد · أسرع تنزيل") : TR("صورة + صوت · تنزيل ودمج"))
                        .font(NX.ar(11))
                        .foregroundStyle(NX.text3)
                }
                Spacer(minLength: 6)
                Text(option.bytes > 0 ? fileSize(option.bytes) : "—")
                    .font(NX.ar(12))
                    .foregroundStyle(NX.text2)
            }
            .padding(.horizontal, 10)
            .frame(height: 54)
        }
        .buttonStyle(Pressable(scale: 0.99))
    }

    /// the open video's own still, so the picker reads at a glance
    private var thumbURL: URL? {
        if let t = info.thumbnailUrl, t.hasPrefix("asset:") { return URL(string: t) }
        if let t = info.thumbnailUrl, let u = URL(string: t) { return u }
        return URL(string: "https://i.ytimg.com/vi/\(videoID)/hqdefault.jpg")
    }

    private func fileSize(_ bytes: Int64) -> String { Fmt.bytes(bytes) }
}
