import SwiftUI
import UIKit
import PhotosUI
import AVFoundation
import AVKit
import UniformTypeIdentifiers

struct AlertNotice: Identifiable {
    let id = UUID()
    let message: String
    var onDismiss: (() -> Void)? = nil
}

struct CompatNavigation<Content: View>: View {
    let content: () -> Content

    init(@ViewBuilder content: @escaping () -> Content) {
        self.content = content
    }

    var body: some View {
        NavigationView {
            content()
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }
}

struct BlurEffectView: UIViewRepresentable {
    var style: UIBlurEffect.Style = .systemUltraThinMaterialDark

    func makeUIView(context: Context) -> UIVisualEffectView {
        UIVisualEffectView(effect: UIBlurEffect(style: style))
    }

    func updateUIView(_ uiView: UIVisualEffectView, context: Context) {}
}

struct CompatTextField: View {
    let placeholder: String
    @Binding var text: String
    var isSecure: Bool = false
    var autoCapNone: Bool = false

    var body: some View {
        ZStack(alignment: .leading) {
            if text.isEmpty {
                Text(placeholder)
                    .foregroundColor(VSTheme.subtitle.opacity(0.68))
                    .font(.system(size: 14.5))
            }

            if isSecure {
                SecureField("", text: $text)
                    .foregroundColor(.white)
                    .font(.system(size: 14.5))
                    .disableAutocorrection(true)
            } else {
                TextField("", text: $text)
                    .foregroundColor(.white)
                    .font(.system(size: 14.5))
                    .autocapitalization(autoCapNone ? .none : .sentences)
                    .disableAutocorrection(true)
            }
        }
    }
}

// MARK: - Remote Image & Video Thumbnail Caching

final class ImageCacheStore {
    static let shared = ImageCacheStore()
    let cache = NSCache<NSString, UIImage>()

    private init() {
        cache.countLimit = 240
    }
}

final class RemoteImageLoader: ObservableObject {
    @Published var image: UIImage? = nil
    @Published var isLoading: Bool = false

    private var currentURL: String = ""
    private var task: URLSessionDataTask?

    func load(urlString: String) {
        guard !urlString.isEmpty else { return }
        if currentURL == urlString && (image != nil || isLoading) { return }

        currentURL = urlString
        task?.cancel()

        if let cached = ImageCacheStore.shared.cache.object(forKey: urlString as NSString) {
            self.image = cached
            self.isLoading = false
            return
        }

        guard let url = URL(string: urlString) else { return }
        isLoading = true

        task = URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
            guard let self = self else { return }
            let decoded: UIImage? = data.flatMap { UIImage(data: $0) }
            if let img = decoded {
                ImageCacheStore.shared.cache.setObject(img, forKey: urlString as NSString)
            }
            DispatchQueue.main.async {
                if self.currentURL == urlString {
                    self.image = decoded
                    self.isLoading = false
                }
            }
        }
        task?.resume()
    }

    deinit {
        task?.cancel()
    }
}

struct RemoteImageView<Placeholder: View>: View {
    let urlString: String
    var contentMode: ContentMode = .fill
    let placeholder: () -> Placeholder

    @StateObject private var loader = RemoteImageLoader()

    init(urlString: String, contentMode: ContentMode = .fill, @ViewBuilder placeholder: @escaping () -> Placeholder) {
        self.urlString = urlString
        self.contentMode = contentMode
        self.placeholder = placeholder
    }

    var body: some View {
        Group {
            if let uiImage = loader.image {
                Image(uiImage: uiImage)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
            } else {
                placeholder()
            }
        }
        .id(urlString)
        .onAppear {
            loader.load(urlString: urlString)
        }
    }
}

final class VideoThumbnailLoader: ObservableObject {
    @Published var thumbnail: UIImage? = nil
    private var loadedURL: String = ""

    func load(urlString: String) {
        guard !urlString.isEmpty, loadedURL != urlString else { return }
        loadedURL = urlString
        let cacheKey = "vthumb_\(urlString)" as NSString
        if let cached = ImageCacheStore.shared.cache.object(forKey: cacheKey) {
            self.thumbnail = cached
            return
        }
        guard let url = URL(string: urlString) else { return }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let asset = AVURLAsset(url: url)
            let gen = AVAssetImageGenerator(asset: asset)
            gen.appliesPreferredTrackTransform = true
            gen.maximumSize = CGSize(width: 480, height: 480)
            let time = CMTime(seconds: 0.2, preferredTimescale: 600)
            let cgImg = (try? gen.copyCGImage(at: time, actualTime: nil))
                ?? (try? gen.copyCGImage(at: .zero, actualTime: nil))
            if let cg = cgImg {
                let uiImg = UIImage(cgImage: cg)
                ImageCacheStore.shared.cache.setObject(uiImg, forKey: cacheKey)
                DispatchQueue.main.async {
                    if self?.loadedURL == urlString {
                        self?.thumbnail = uiImg
                    }
                }
            }
        }
    }
}

struct RemoteVideoThumbnailView: View {
    let urlString: String
    var contentMode: ContentMode = .fill
    @StateObject private var loader = VideoThumbnailLoader()

    var body: some View {
        ZStack {
            if let img = loader.thumbnail {
                Image(uiImage: img)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
            } else {
                VSTheme.cardBottom.opacity(0.85)
                Image(systemName: "video.fill")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundColor(VSTheme.accent.opacity(0.8))
            }
        }
        .id(urlString)
        .onAppear {
            loader.load(urlString: urlString)
        }
    }
}

// MARK: - Native AVPlayerViewController Wrapper (Sample Video Hero & Fullscreen Video)

struct InlineVideoPlayerView: UIViewControllerRepresentable {
    let url: URL
    var autoPlay: Bool = true
    var loop: Bool = true

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let vc = AVPlayerViewController()
        vc.showsPlaybackControls = true
        vc.entersFullScreenWhenPlaybackBegins = false
        vc.exitsFullScreenWhenPlaybackEnds = false
        vc.view.backgroundColor = .black

        let player = AVPlayer(url: url)
        player.actionAtItemEnd = .none
        vc.player = player
        context.coordinator.bind(player: player, url: url, loop: loop)

        if autoPlay {
            player.play()
        }
        return vc
    }

    func updateUIViewController(_ uiViewController: AVPlayerViewController, context: Context) {
        if context.coordinator.currentURL != url {
            let newPlayer = AVPlayer(url: url)
            newPlayer.actionAtItemEnd = .none
            uiViewController.player?.pause()
            uiViewController.player = newPlayer
            context.coordinator.bind(player: newPlayer, url: url, loop: loop)
            if autoPlay {
                newPlayer.play()
            }
        }
    }

    static func dismantleUIViewController(_ uiViewController: AVPlayerViewController, coordinator: Coordinator) {
        coordinator.cleanup()
        uiViewController.player?.pause()
        uiViewController.player = nil
    }

    final class Coordinator {
        var currentURL: URL?
        private var endObserver: NSObjectProtocol?
        private weak var playerRef: AVPlayer?

        func bind(player: AVPlayer, url: URL, loop: Bool) {
            cleanup()
            currentURL = url
            playerRef = player
            if loop, let item = player.currentItem {
                endObserver = NotificationCenter.default.addObserver(
                    forName: .AVPlayerItemDidPlayToEndTime,
                    object: item,
                    queue: .main
                ) { [weak player] _ in
                    player?.seek(to: .zero)
                    player?.play()
                }
            }
        }

        func cleanup() {
            if let obs = endObserver {
                NotificationCenter.default.removeObserver(obs)
                endObserver = nil
            }
            playerRef?.pause()
        }

        deinit {
            cleanup()
        }
    }
}

// MARK: - Media Picker (Photos + Videos OR Single Sample Video)

enum MediaPickerFilterMode {
    case imagesAndVideos
    case singleVideo
}

struct CompatMediaPicker: UIViewControllerRepresentable {
    var mode: MediaPickerFilterMode = .imagesAndVideos
    var maxCount: Int = 30
    var onPick: ([UploadDraftItem]) -> Void
    @Environment(\.presentationMode) private var presentationMode

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var config = PHPickerConfiguration()
        switch mode {
        case .imagesAndVideos:
            config.selectionLimit = maxCount
            config.filter = .any(of: [.images, .videos])
        case .singleVideo:
            config.selectionLimit = 1
            config.filter = .videos
        }
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: PHPickerViewController, context: Context) {}

    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let parent: CompatMediaPicker

        init(parent: CompatMediaPicker) {
            self.parent = parent
        }

        private static func makeLocalVideoThumbnail(url: URL) -> UIImage? {
            let asset = AVAsset(url: url)
            let gen = AVAssetImageGenerator(asset: asset)
            gen.appliesPreferredTrackTransform = true
            gen.maximumSize = CGSize(width: 400, height: 400)
            let time = CMTime(seconds: 0.15, preferredTimescale: 600)
            if let cg = (try? gen.copyCGImage(at: time, actualTime: nil)) ?? (try? gen.copyCGImage(at: .zero, actualTime: nil)) {
                return UIImage(cgImage: cg)
            }
            return nil
        }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            parent.presentationMode.wrappedValue.dismiss()
            guard !results.isEmpty else { return }

            let group = DispatchGroup()
            let lock = NSLock()
            var collected: [(Int, UploadDraftItem)] = []

            for (idx, result) in results.enumerated() {
                let provider = result.itemProvider
                group.enter()

                // 1. Check Video first if conforming to movie/video
                if provider.hasItemConformingToTypeIdentifier(UTType.movie.identifier) {
                    provider.loadFileRepresentation(forTypeIdentifier: UTType.movie.identifier) { tempURL, _ in
                        defer { group.leave() }
                        guard let tempURL = tempURL else { return }
                        let ext = tempURL.pathExtension.isEmpty ? "mp4" : tempURL.pathExtension.lowercased()
                        let fileName = "video_\(Int(Date().timeIntervalSince1970))_\(idx)_\(Int.random(in: 100...999)).\(ext)"
                        let localCopy = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
                        try? FileManager.default.removeItem(at: localCopy)
                        guard (try? FileManager.default.copyItem(at: tempURL, to: localCopy)) != nil,
                              let videoData = try? Data(contentsOf: localCopy),
                              !videoData.isEmpty else {
                            return
                        }
                        let thumb = Self.makeLocalVideoThumbnail(url: localCopy)
                        let mime = ext == "mov" ? "video/quicktime" : "video/mp4"
                        let draft = UploadDraftItem(
                            filename: fileName,
                            mimeType: mime,
                            kind: .video,
                            data: videoData,
                            previewImage: thumb,
                            localVideoURL: localCopy
                        )
                        lock.lock()
                        collected.append((idx, draft))
                        lock.unlock()
                    }
                } else if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                    provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                        if let raw = data, let uiImg = UIImage(data: raw) {
                            let pngData = uiImg.pngData() ?? raw
                            let draft = UploadDraftItem(
                                filename: "qr_\(Int(Date().timeIntervalSince1970))_\(idx)_\(Int.random(in: 100...999)).png",
                                mimeType: "image/png",
                                kind: .image,
                                data: pngData,
                                previewImage: uiImg,
                                localVideoURL: nil
                            )
                            lock.lock()
                            collected.append((idx, draft))
                            lock.unlock()
                            group.leave()
                        } else if provider.canLoadObject(ofClass: UIImage.self) {
                            provider.loadObject(ofClass: UIImage.self) { obj, _ in
                                if let uiImg = obj as? UIImage, let pngData = uiImg.pngData() {
                                    let draft = UploadDraftItem(
                                        filename: "qr_\(Int(Date().timeIntervalSince1970))_\(idx)_\(Int.random(in: 100...999)).png",
                                        mimeType: "image/png",
                                        kind: .image,
                                        data: pngData,
                                        previewImage: uiImg,
                                        localVideoURL: nil
                                    )
                                    lock.lock()
                                    collected.append((idx, draft))
                                    lock.unlock()
                                }
                                group.leave()
                            }
                        } else {
                            group.leave()
                        }
                    }
                } else {
                    group.leave()
                }
            }

            group.notify(queue: .main) {
                let ordered = collected.sorted(by: { $0.0 < $1.0 }).map { $0.1 }
                if !ordered.isEmpty {
                    self.parent.onPick(ordered)
                }
            }
        }
    }
}

// MARK: - Reliable VSPack / File Document Picker (asCopy: true — fixes VSPack file picking on iOS!)

struct CompatDocumentPicker: UIViewControllerRepresentable {
    var allowsMultiple: Bool = true
    var rejectImagesAndVideos: Bool = true
    var onPick: (_ items: [UploadDraftItem], _ rejectedMediaCount: Int) -> Void
    @Environment(\.presentationMode) private var presentationMode

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.item, .data, .content], asCopy: true)
        picker.allowsMultipleSelection = allowsMultiple
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let parent: CompatDocumentPicker

        init(parent: CompatDocumentPicker) {
            self.parent = parent
        }

        private func readDocumentData(at url: URL) -> Data? {
            if let direct = try? Data(contentsOf: url), !direct.isEmpty {
                return direct
            }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }

            if let directScoped = try? Data(contentsOf: url), !directScoped.isEmpty {
                return directScoped
            }

            var coordinatedData: Data? = nil
            let coordinator = NSFileCoordinator()
            var coordErr: NSError?
            coordinator.coordinate(readingItemAt: url, options: [], error: &coordErr) { newURL in
                coordinatedData = try? Data(contentsOf: newURL)
            }
            return coordinatedData
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            var items: [UploadDraftItem] = []
            var rejected = 0

            for url in urls {
                let fileName = url.lastPathComponent.isEmpty ? "pack_\(Int(Date().timeIntervalSince1970)).vspack" : url.lastPathComponent

                if parent.rejectImagesAndVideos {
                    if PackMediaKind.isImageFilename(fileName) || PackMediaKind.isVideoFilename(fileName) {
                        rejected += 1
                        continue
                    }
                }

                guard let data = readDocumentData(at: url), !data.isEmpty else {
                    continue
                }

                // Extra safety: if extension was stripped or disguised, block raw image bytes in VSPack!
                if parent.rejectImagesAndVideos {
                    let ext = PackMediaKind.extractExtension(from: fileName)
                    let knownPackExts: Set<String> = ["vspack", "zip", "rar", "7z", "plist", "json"]
                    if !knownPackExts.contains(ext), UIImage(data: data) != nil {
                        rejected += 1
                        continue
                    }
                }

                items.append(
                    UploadDraftItem(
                        filename: fileName,
                        mimeType: "application/octet-stream",
                        kind: .file,
                        data: data,
                        previewImage: nil,
                        localVideoURL: nil
                    )
                )
            }

            DispatchQueue.main.async {
                self.parent.onPick(items, rejected)
            }
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {}
    }
}

// MARK: - Top Presenter & Compatibility Modifiers

enum TopPresenter {
    static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let keyWindow = scenes
            .flatMap { $0.windows }
            .first(where: { $0.isKeyWindow }) ?? scenes.flatMap { $0.windows }.first

        var top = keyWindow?.rootViewController
        while let presented = top?.presentedViewController {
            top = presented
        }
        return top
    }

    static func presentShareSheet(items: [Any]) {
        guard !items.isEmpty, let top = topViewController() else { return }
        let activity = UIActivityViewController(activityItems: items, applicationActivities: nil)
        if let pop = activity.popoverPresentationController {
            pop.sourceView = top.view
            pop.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY, width: 1, height: 1)
            pop.permittedArrowDirections = []
        }
        top.present(activity, animated: true)
    }
}

struct CompatHideNavBarModifier: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 16.0, *) {
            content.toolbar(.hidden, for: .navigationBar)
        } else {
            content.navigationBarHidden(true)
        }
    }
}

struct CompatTintModifier: ViewModifier {
    let color: Color

    func body(content: Content) -> some View {
        if #available(iOS 15.0, *) {
            content.tint(color)
        } else {
            content.accentColor(color)
        }
    }
}

extension View {
    func compatHideNavBar() -> some View {
        modifier(CompatHideNavBarModifier())
    }

    func compatTint(_ color: Color) -> some View {
        modifier(CompatTintModifier(color: color))
    }
}
