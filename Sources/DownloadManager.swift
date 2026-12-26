import Foundation
import Combine
import Photos
import SwiftUI
import UIKit

final class DownloadManager: ObservableObject {
    @Published var activePackID: String? = nil
    @Published var activeSingleURL: String? = nil
    @Published var isBatchBusy: Bool = false
    @Published var statusText: String = ""
    @Published var toastMessage: String? = nil
    @Published var alertNotice: AlertNotice? = nil

    private var toastWorkItem: DispatchWorkItem?

    func showToast(_ text: String) {
        DispatchQueue.main.async {
            self.toastWorkItem?.cancel()
            withAnimation(.easeInOut(duration: 0.2)) {
                self.toastMessage = text
            }
            let work = DispatchWorkItem { [weak self] in
                withAnimation(.easeInOut(duration: 0.2)) {
                    self?.toastMessage = nil
                }
            }
            self.toastWorkItem = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.4, execute: work)
        }
    }

    // 1. Download a single image, video, or VSPack file
    func downloadSingle(item: PackMediaItem, packName: String) {
        guard !isBatchBusy, activeSingleURL == nil else { return }
        activeSingleURL = item.url

        requestPhotoPermissionIfNeeded(for: [item]) { [weak self] canSavePhotos in
            guard let self = self else { return }
            self.downloadAndPersistItem(item, index: 0, canSavePhotos: canSavePhotos) { savedPhoto, savedVideo, docURL in
                DispatchQueue.main.async {
                    self.activeSingleURL = nil
                    if let doc = docURL {
                        TopPresenter.presentShareSheet(items: [doc])
                    } else if !canSavePhotos {
                        self.alertNotice = AlertNotice(message: "Vui lòng bật quyền Thêm Ảnh trong Cài đặt > VideoStar Code.")
                    } else if savedPhoto {
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                        self.showToast("Đã lưu ảnh vào Thư viện!")
                    } else if savedVideo {
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                        self.showToast("Đã lưu video vào Thư viện!")
                    } else {
                        self.alertNotice = AlertNotice(message: "Không thể tải mục này. Vui lòng thử lại.")
                    }
                }
            }
        }
    }

    // 2. Download ALL items in a pack
    func downloadAll(pack: CodePack) {
        guard !pack.items.isEmpty, !isBatchBusy, activeSingleURL == nil else { return }
        activePackID = pack.id
        runBatchDownload(items: pack.items, packName: pack.name, completion: nil)
    }

    // 3. Download SELECTED items (after 1-2s long-press multi-select!)
    func downloadSelected(items: [PackMediaItem], packName: String, completion: (() -> Void)? = nil) {
        guard !items.isEmpty, !isBatchBusy, activeSingleURL == nil else { return }
        runBatchDownload(items: items, packName: packName, completion: completion)
    }

    private func runBatchDownload(items: [PackMediaItem], packName: String, completion: (() -> Void)?) {
        isBatchBusy = true
        statusText = "0/\(items.count)"

        requestPhotoPermissionIfNeeded(for: items) { [weak self] canSavePhotos in
            guard let self = self else { return }
            self.processBatchIndex(
                0,
                items: items,
                packName: packName,
                canSavePhotos: canSavePhotos,
                savedMediaCount: 0,
                exportedDocs: [],
                completion: completion
            )
        }
    }

    private func requestPhotoPermissionIfNeeded(for items: [PackMediaItem], done: @escaping (Bool) -> Void) {
        let needsPhotoLib = items.contains { $0.kind == .image || $0.kind == .video }
        if !needsPhotoLib {
            done(false)
            return
        }
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            let allowed = (status == .authorized || status == .limited)
            done(allowed)
        }
    }

    private func processBatchIndex(
        _ index: Int,
        items: [PackMediaItem],
        packName: String,
        canSavePhotos: Bool,
        savedMediaCount: Int,
        exportedDocs: [URL],
        completion: (() -> Void)?
    ) {
        let total = items.count
        if index >= total {
            DispatchQueue.main.async {
                self.activePackID = nil
                self.isBatchBusy = false
                self.statusText = ""
                completion?()

                if !exportedDocs.isEmpty {
                    TopPresenter.presentShareSheet(items: exportedDocs)
                    if savedMediaCount > 0 {
                        self.showToast("Đã lưu \(savedMediaCount) ảnh/video & mở \(exportedDocs.count) tệp!")
                    }
                } else if !canSavePhotos {
                    self.alertNotice = AlertNotice(message: "Vui lòng bật quyền Thêm Ảnh trong Cài đặt > VideoStar Code.")
                } else {
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    self.alertNotice = AlertNotice(message: "Đã lưu thành công \(savedMediaCount)/\(total) mục của \"\(packName)\" vào Thư viện ảnh!")
                }
            }
            return
        }

        DispatchQueue.main.async {
            self.statusText = "\(index + 1)/\(total)"
        }

        let item = items[index]
        downloadAndPersistItem(item, index: index, canSavePhotos: canSavePhotos) { [weak self] savedPhoto, savedVideo, docURL in
            guard let self = self else { return }
            var nextDocs = exportedDocs
            if let doc = docURL {
                nextDocs.append(doc)
            }
            let delta = (savedPhoto || savedVideo) ? 1 : 0
            self.processBatchIndex(
                index + 1,
                items: items,
                packName: packName,
                canSavePhotos: canSavePhotos,
                savedMediaCount: savedMediaCount + delta,
                exportedDocs: nextDocs,
                completion: completion
            )
        }
    }

    private func downloadAndPersistItem(
        _ item: PackMediaItem,
        index: Int,
        canSavePhotos: Bool,
        done: @escaping (_ savedPhoto: Bool, _ savedVideo: Bool, _ docURL: URL?) -> Void
    ) {
        guard let url = URL(string: item.url) else {
            done(false, false, nil)
            return
        }

        URLSession.shared.dataTask(with: url) { data, _, _ in
            guard let data = data, !data.isEmpty else {
                done(false, false, nil)
                return
            }

            switch item.kind {
            case .image:
                if let image = UIImage(data: data) {
                    guard canSavePhotos else {
                        done(false, false, nil)
                        return
                    }
                    PHPhotoLibrary.shared().performChanges({
                        PHAssetChangeRequest.creationRequestForAsset(from: image)
                    }, completionHandler: { success, _ in
                        done(success, false, nil)
                    })
                } else {
                    let doc = Self.writeTempDocument(data: data, preferredName: item.filename, fallbackName: "code_\(index + 1).vspack")
                    done(false, false, doc)
                }

            case .video:
                guard canSavePhotos else {
                    done(false, false, nil)
                    return
                }
                let ext = PackMediaKind.extractExtension(from: item.filename).isEmpty
                    ? (PackMediaKind.extractExtension(from: item.url).isEmpty ? "mp4" : PackMediaKind.extractExtension(from: item.url))
                    : PackMediaKind.extractExtension(from: item.filename)
                let tmpVid = FileManager.default.temporaryDirectory.appendingPathComponent("save_vid_\(UUID().uuidString).\(ext)")
                guard (try? data.write(to: tmpVid, options: .atomic)) != nil else {
                    done(false, false, nil)
                    return
                }
                PHPhotoLibrary.shared().performChanges({
                    PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: tmpVid)
                }, completionHandler: { success, _ in
                    try? FileManager.default.removeItem(at: tmpVid)
                    if success {
                        done(false, true, nil)
                    } else {
                        // Fallback to share sheet if unusual codec isn't supported by Camera Roll
                        let doc = Self.writeTempDocument(data: data, preferredName: item.filename, fallbackName: "video_\(index + 1).\(ext)")
                        done(false, false, doc)
                    }
                })

            case .file:
                let doc = Self.writeTempDocument(data: data, preferredName: item.filename, fallbackName: "pack_\(index + 1).vspack")
                done(false, false, doc)
            }
        }.resume()
    }

    private static let envelopeMagic = Data("VSPKRAW1".utf8)

    private static func unwrapEnvelopeIfNeeded(_ raw: Data) -> Data {
        if raw.count >= 8 && raw.prefix(8) == envelopeMagic {
            return raw.subdata(in: 8..<raw.count)
        }
        return raw
    }

    private static func writeTempDocument(data: Data, preferredName: String, fallbackName: String) -> URL? {
        let unwrapped = unwrapEnvelopeIfNeeded(data)
        let clean = preferredName.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName = clean.isEmpty ? fallbackName : (clean as NSString).lastPathComponent
        let dest = FileManager.default.temporaryDirectory.appendingPathComponent(finalName)
        try? FileManager.default.removeItem(at: dest)
        if (try? unwrapped.write(to: dest, options: .atomic)) != nil {
            return dest
        }
        return nil
    }
}
