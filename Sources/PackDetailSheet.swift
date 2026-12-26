import SwiftUI
import UIKit

enum DetailPreviewModal: Identifiable {
    case image(PackMediaItem)
    case video(PackMediaItem)

    var id: String {
        switch self {
        case .image(let it): return "img_\(it.id)"
        case .video(let it): return "vid_\(it.id)"
        }
    }
}

struct PackDetailSheet: View {
    let pack: CodePack
    @ObservedObject var downloader: DownloadManager
    @Environment(\.presentationMode) private var presentationMode

    @State private var isSelectionMode: Bool = false
    @State private var selectedIDs: Set<String> = []
    @State private var previewModal: DetailPreviewModal? = nil

    private let columns = [GridItem(.flexible(), spacing: 11), GridItem(.flexible(), spacing: 11)]

    private var selectedItems: [PackMediaItem] {
        pack.items.filter { selectedIDs.contains($0.id) }
    }

    var body: some View {
        CompatNavigation {
            ZStack {
                MotionPoolBackground(dimOpacity: 0.52)

                VStack(spacing: 0) {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 14) {
                            // 1. SAMPLE VIDEO ALWAYS DISPLAYS AT THE VERY TOP FIRST!
                            if let sampleStr = pack.sampleVideo, let sampleURL = URL(string: sampleStr) {
                                sampleVideoHeroCard(url: sampleURL, rawURL: sampleStr)
                            }

                            // 2. Pack Info & Multi-Select Toggle Bar
                            packMetaCard

                            if pack.resolvedCategory != .vspack {
                                HStack(spacing: 7) {
                                    Image(systemName: "hand.tap.fill")
                                        .font(.system(size: 12.5))
                                        .foregroundColor(VSTheme.accent)
                                    Text("Bấm nút ⬇ trên từng mục để tải lẻ, hoặc đè giữ 1–2 giây vào ảnh để chọn nhiều ảnh cần tải.")
                                        .font(.system(size: 11.5, weight: .medium))
                                        .foregroundColor(VSTheme.subtitle)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 9)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .vsGlassCard(cornerRadius: 12)
                                .padding(.horizontal, 14)
                            }

                            // 3. Items Grid (Images, Videos, or VSPack Files)
                            LazyVGrid(columns: columns, spacing: 11) {
                                ForEach(pack.items) { item in
                                    mediaItemCard(item)
                                }
                            }
                            .padding(.horizontal, 14)
                            .padding(.bottom, isSelectionMode ? 90 : 28)
                        }
                        .padding(.top, 10)
                    }

                    // 4. Floating Bottom Multi-Select Action Bar
                    if isSelectionMode {
                        selectionBottomBar
                    }
                }

                if let toast = downloader.toastMessage {
                    VStack {
                        Spacer()
                        Text(toast)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(VSTheme.cardBottom.opacity(0.95))
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(VSTheme.accent, lineWidth: 1))
                            .padding(.bottom, isSelectionMode ? 76 : 22)
                    }
                }
            }
            .navigationBarTitle(pack.name, displayMode: .inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Đóng") {
                        presentationMode.wrappedValue.dismiss()
                    }
                    .foregroundColor(VSTheme.accent)
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        downloader.downloadAll(pack: pack)
                    } label: {
                        Text(downloader.isBatchBusy ? "Đang tải \(downloader.statusText)" : "Tải tất cả (\(pack.items.count))")
                            .font(.system(size: 13.5, weight: .bold))
                            .foregroundColor(VSTheme.accent)
                    }
                    .disabled(downloader.isBatchBusy || pack.items.isEmpty)
                }
            }
            .sheet(item: $previewModal) { modal in
                switch modal {
                case .image(let item):
                    FullscreenImagePreviewSheet(item: item, packName: pack.name, downloader: downloader)
                case .video(let item):
                    FullscreenVideoPreviewSheet(item: item, packName: pack.name, downloader: downloader)
                }
            }
            .alert(item: $downloader.alertNotice) { notice in
                Alert(
                    title: Text("Thông báo"),
                    message: Text(notice.message),
                    dismissButton: .default(Text("Đóng"))
                )
            }
        }
        .compatTint(VSTheme.accent)
    }

    private func sampleVideoHeroCard(url: URL, rawURL: String) -> some View {
        let sampleItem = PackMediaItem(url: rawURL, filename: "\(pack.name)_video_mau.mp4", kind: .video)
        return VStack(spacing: 0) {
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: "play.rectangle.fill")
                        .foregroundColor(VSTheme.accent)
                    Text("Video mẫu xem trước")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                }
                Spacer()
                Button {
                    downloader.downloadSingle(item: sampleItem, packName: pack.name)
                } label: {
                    HStack(spacing: 4) {
                        if downloader.activeSingleURL == rawURL {
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle(tint: VSTheme.accent))
                                .scaleEffect(0.7)
                        } else {
                            Image(systemName: "arrow.down.circle.fill")
                                .font(.system(size: 12.5))
                        }
                        Text("Tải mẫu")
                            .font(.system(size: 11.5, weight: .bold))
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(VSTheme.accent.opacity(0.18))
                    .foregroundColor(VSTheme.accent)
                    .clipShape(Capsule())
                }
                .disabled(downloader.activeSingleURL != nil || downloader.isBatchBusy)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(VSTheme.cardTop.opacity(0.85))

            InlineVideoPlayerView(url: url, autoPlay: true, loop: true)
                .frame(height: 235)
                .background(Color.black)
        }
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(VSTheme.accent.opacity(0.65), lineWidth: 1.2)
        )
        .shadow(color: Color.black.opacity(0.35), radius: 12, x: 0, y: 6)
        .padding(.horizontal, 14)
    }

    private var packMetaCard: some View {
        HStack(spacing: 8) {
            Text(pack.resolvedCategory.rawValue)
                .font(.system(size: 11.5, weight: .bold))
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(pack.resolvedCategory.badgeTint.opacity(0.24))
                .foregroundColor(pack.resolvedCategory.badgeTint)
                .clipShape(Capsule())

            Text("Bởi: \(pack.author) • \(pack.items.count) mục")
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(VSTheme.subtitle)
                .lineLimit(1)

            Spacer(minLength: 4)

            if pack.items.count > 1 {
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        isSelectionMode.toggle()
                        if !isSelectionMode {
                            selectedIDs.removeAll()
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: isSelectionMode ? "xmark.circle.fill" : "checkmark.circle")
                            .font(.system(size: 12, weight: .bold))
                        Text(isSelectionMode ? "Đóng chọn" : "Chọn nhiều")
                            .font(.system(size: 12, weight: .bold))
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(isSelectionMode ? Color.white.opacity(0.18) : VSTheme.accent.opacity(0.18))
                    .foregroundColor(VSTheme.accent)
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(VSTheme.accent.opacity(0.5), lineWidth: 1))
                }
            }
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 10)
        .vsGlassCard(cornerRadius: 14)
        .padding(.horizontal, 14)
    }

    private func mediaItemCard(_ item: PackMediaItem) -> some View {
        let isSelected = selectedIDs.contains(item.id)
        let isSingleDownloading = (downloader.activeSingleURL == item.url)

        return ZStack {
            // Card Content
            Group {
                switch item.kind {
                case .image:
                    RemoteImageView(urlString: item.url, contentMode: .fit) {
                        ZStack {
                            VSTheme.cardBottom.opacity(0.72)
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle(tint: VSTheme.accent))
                        }
                    }
                    .frame(minHeight: 158, maxHeight: 190)
                    .frame(maxWidth: .infinity)
                    .background(Color.black.opacity(0.28))

                case .video:
                    ZStack {
                        RemoteVideoThumbnailView(urlString: item.url, contentMode: .fill)
                            .frame(height: 165)
                            .frame(maxWidth: .infinity)
                            .clipped()

                        Color.black.opacity(0.24)

                        VStack(spacing: 5) {
                            Image(systemName: "play.circle.fill")
                                .font(.system(size: 36))
                                .foregroundColor(.white)
                                .shadow(radius: 6)
                            Text("VIDEO CODE")
                                .font(.system(size: 9.5, weight: .heavy))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Color.black.opacity(0.68))
                                .foregroundColor(VSTheme.accent)
                                .clipShape(Capsule())
                        }
                    }
                    .frame(height: 165)

                case .file:
                    VStack(spacing: 8) {
                        Image(systemName: "shippingbox.fill")
                            .font(.system(size: 30, weight: .semibold))
                            .foregroundColor(VSTheme.green)
                        Text(item.filename)
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundColor(.white)
                            .lineLimit(2)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 8)
                        Text("Chạm để tải / mở VSPack")
                            .font(.system(size: 10))
                            .foregroundColor(VSTheme.subtitle)
                    }
                    .frame(height: 154)
                    .frame(maxWidth: .infinity)
                    .background(VSTheme.cardBottom.opacity(0.82))
                }
            }

            // Overlays: Selection Checkmark OR Individual Download Button
            VStack {
                HStack {
                    Spacer()
                    if isSelectionMode {
                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 23, weight: .bold))
                            .foregroundColor(isSelected ? VSTheme.accent : .white.opacity(0.85))
                            .background(Circle().fill(Color.black.opacity(0.55)))
                            .padding(8)
                    }
                }
                Spacer()
                if !isSelectionMode {
                    HStack {
                        Spacer()
                        Button {
                            downloader.downloadSingle(item: item, packName: pack.name)
                        } label: {
                            HStack(spacing: 4) {
                                if isSingleDownloading {
                                    ProgressView()
                                        .progressViewStyle(CircularProgressViewStyle(tint: VSTheme.pillText))
                                        .scaleEffect(0.7)
                                } else {
                                    Image(systemName: "arrow.down.to.line")
                                        .font(.system(size: 11, weight: .heavy))
                                }
                                Text("Tải")
                                    .font(.system(size: 11.5, weight: .heavy))
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(VSTheme.accent.opacity(0.94))
                            .foregroundColor(VSTheme.pillText)
                            .clipShape(Capsule())
                            .shadow(color: Color.black.opacity(0.45), radius: 5, x: 0, y: 2)
                        }
                        .disabled(downloader.activeSingleURL != nil || downloader.isBatchBusy)
                        .padding(8)
                    }
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 13))
        .overlay(
            RoundedRectangle(cornerRadius: 13)
                .stroke(
                    isSelected ? VSTheme.accent : VSTheme.border.opacity(0.6),
                    lineWidth: isSelected ? 2.5 : 1
                )
        )
        .scaleEffect(isSelected ? 0.97 : 1.0)
        .contentShape(Rectangle())
        .onTapGesture {
            if isSelectionMode {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                if selectedIDs.contains(item.id) {
                    selectedIDs.remove(item.id)
                } else {
                    selectedIDs.insert(item.id)
                }
            } else {
                switch item.kind {
                case .image:
                    previewModal = .image(item)
                case .video:
                    previewModal = .video(item)
                case .file:
                    downloader.downloadSingle(item: item, packName: pack.name)
                }
            }
        }
        .onLongPressGesture(minimumDuration: 1.0) {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            withAnimation(.easeInOut(duration: 0.18)) {
                isSelectionMode = true
                selectedIDs.insert(item.id)
            }
        }
    }

    private var selectionBottomBar: some View {
        HStack(spacing: 10) {
            Button {
                if selectedIDs.count == pack.items.count {
                    selectedIDs.removeAll()
                } else {
                    selectedIDs = Set(pack.items.map { $0.id })
                }
            } label: {
                Text(selectedIDs.count == pack.items.count ? "Bỏ chọn" : "Chọn hết")
                    .font(.system(size: 12.5, weight: .bold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(Color.white.opacity(0.12))
                    .foregroundColor(.white)
                    .clipShape(Capsule())
            }

            Button {
                withAnimation(.easeInOut(duration: 0.18)) {
                    isSelectionMode = false
                    selectedIDs.removeAll()
                }
            } label: {
                Text("Huỷ")
                    .font(.system(size: 12.5, weight: .bold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(Color.white.opacity(0.12))
                    .foregroundColor(.white.opacity(0.85))
                    .clipShape(Capsule())
            }

            Spacer()

            Button {
                let targets = selectedItems
                downloader.downloadSelected(items: targets, packName: pack.name) {
                    withAnimation {
                        isSelectionMode = false
                        selectedIDs.removeAll()
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    if downloader.isBatchBusy {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: VSTheme.pillText))
                            .scaleEffect(0.75)
                        Text(downloader.statusText)
                    } else {
                        Image(systemName: "arrow.down.circle.fill")
                        Text("Tải đã chọn (\(selectedIDs.count))")
                    }
                }
                .font(.system(size: 13, weight: .bold))
                .padding(.horizontal, 15)
                .padding(.vertical, 10)
                .background(selectedIDs.isEmpty ? VSTheme.accent.opacity(0.4) : VSTheme.accent)
                .foregroundColor(VSTheme.pillText)
                .clipShape(Capsule())
            }
            .disabled(selectedIDs.isEmpty || downloader.isBatchBusy)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(VSTheme.cardBottom.opacity(0.96))
        .overlay(
            Rectangle()
                .fill(VSTheme.border)
                .frame(height: 1),
            alignment: .top
        )
    }
}

// MARK: - Fullscreen Image & Video Preview Sheets

struct FullscreenImagePreviewSheet: View {
    let item: PackMediaItem
    let packName: String
    @ObservedObject var downloader: DownloadManager
    @Environment(\.presentationMode) private var presentationMode

    var body: some View {
        CompatNavigation {
            ZStack {
                Color.black.edgesIgnoringSafeArea(.all)
                RemoteImageView(urlString: item.url, contentMode: .fit) {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: VSTheme.accent))
                }
                .padding(12)
            }
            .navigationBarTitle(item.filename, displayMode: .inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Đóng") {
                        presentationMode.wrappedValue.dismiss()
                    }
                    .foregroundColor(VSTheme.accent)
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        downloader.downloadSingle(item: item, packName: packName)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.down.to.line")
                            Text("Lưu ảnh")
                        }
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(VSTheme.accent)
                    }
                }
            }
        }
    }
}

struct FullscreenVideoPreviewSheet: View {
    let item: PackMediaItem
    let packName: String
    @ObservedObject var downloader: DownloadManager
    @Environment(\.presentationMode) private var presentationMode

    var body: some View {
        CompatNavigation {
            ZStack {
                Color.black.edgesIgnoringSafeArea(.all)
                if let url = URL(string: item.url) {
                    InlineVideoPlayerView(url: url, autoPlay: true, loop: true)
                        .edgesIgnoringSafeArea(.bottom)
                }
            }
            .navigationBarTitle("Xem Video Code", displayMode: .inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Đóng") {
                        presentationMode.wrappedValue.dismiss()
                    }
                    .foregroundColor(VSTheme.accent)
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        downloader.downloadSingle(item: item, packName: packName)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.down.to.line")
                            Text("Lưu video")
                        }
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(VSTheme.accent)
                    }
                }
            }
        }
    }
}
