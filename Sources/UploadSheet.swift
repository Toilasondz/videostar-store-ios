import SwiftUI

enum UploadActivePicker: Identifiable {
    case sampleVideo
    case codeImagesAndVideos
    case vspackFilesOnly

    var id: String {
        switch self {
        case .sampleVideo: return "sampleVideo"
        case .codeImagesAndVideos: return "codeImagesAndVideos"
        case .vspackFilesOnly: return "vspackFilesOnly"
        }
    }
}

struct UploadSheet: View {
    @ObservedObject var auth: AuthSession
    var onFinished: () -> Void
    @Environment(\.presentationMode) private var presentationMode

    @State private var name: String = ""
    @State private var category: CodeCategory = .cube
    @State private var authorName: String = ""

    @State private var sampleVideoDraft: UploadDraftItem? = nil
    @State private var draftItems: [UploadDraftItem] = []

    @State private var activePicker: UploadActivePicker? = nil
    @State private var isUploading: Bool = false
    @State private var progressText: String = ""
    @State private var alertNotice: AlertNotice? = nil

    var body: some View {
        CompatNavigation {
            ZStack {
                MotionPoolBackground(dimOpacity: 0.54)

                ScrollView {
                    VStack(alignment: .leading, spacing: 15) {
                        // 1. Code Name
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Tên bộ Code *")
                                .font(.system(size: 12.5, weight: .bold))
                                .foregroundColor(VSTheme.accent)
                            CompatTextField(placeholder: "Nhập tên bộ code...", text: $name)
                                .padding(12)
                                .background(VSTheme.cardBottom.opacity(0.78))
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12)
                                        .stroke(VSTheme.border, lineWidth: 1)
                                )
                        }

                        // 2. Category Selector (enforces VSPack vs Non-VSPack rules)
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Chọn mục phân loại *")
                                .font(.system(size: 12.5, weight: .bold))
                                .foregroundColor(VSTheme.accent)

                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 94), spacing: 8)], spacing: 8) {
                                ForEach(CodeCategory.allCases) { cat in
                                    Button {
                                        switchCategory(to: cat)
                                    } label: {
                                        HStack(spacing: 5) {
                                            Image(systemName: cat.icon)
                                                .font(.system(size: 11, weight: .bold))
                                            Text(cat.rawValue)
                                                .font(.system(size: 12, weight: .bold))
                                        }
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 9)
                                        .background(category == cat ? VSTheme.accent : VSTheme.cardBottom.opacity(0.74))
                                        .foregroundColor(category == cat ? VSTheme.pillText : .white)
                                        .clipShape(RoundedRectangle(cornerRadius: 11))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 11)
                                                .stroke(category == cat ? Color.white.opacity(0.55) : VSTheme.border.opacity(0.7), lineWidth: 1)
                                        )
                                    }
                                }
                            }
                        }

                        // 3. Author Name
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Tên người gửi (tuỳ chọn)")
                                .font(.system(size: 12.5, weight: .bold))
                                .foregroundColor(VSTheme.accent)
                            CompatTextField(
                                placeholder: auth.isLoggedIn ? "hson x pon" : "Nhập tên của bạn...",
                                text: $authorName
                            )
                            .padding(12)
                            .background(VSTheme.cardBottom.opacity(0.78))
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(VSTheme.border, lineWidth: 1)
                            )
                        }

                        // 4. Sample Video Section (Always shown on upload; plays first when pack is opened!)
                        sampleVideoSection

                        // 5. Code Payload Section (Strictly VSPack = Files ONLY; Others = Images & Videos ONLY)
                        payloadSection

                        if !draftItems.isEmpty {
                            draftPreviewStrip
                        }

                        if !auth.isLoggedIn {
                            HStack(spacing: 8) {
                                Image(systemName: "checkmark.shield.fill")
                                    .foregroundColor(VSTheme.accent)
                                Text("Code sau khi gửi sẽ chờ Admin duyệt trước khi hiển thị công khai.")
                                    .font(.system(size: 12))
                                    .foregroundColor(VSTheme.subtitle)
                            }
                            .padding(11)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(VSTheme.cardBottom.opacity(0.7))
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        }

                        Button {
                            startUpload()
                        } label: {
                            HStack(spacing: 8) {
                                if isUploading {
                                    ProgressView()
                                        .progressViewStyle(CircularProgressViewStyle(tint: VSTheme.pillText))
                                    Text(progressText)
                                } else {
                                    Image(systemName: "arrow.up.circle.fill")
                                    Text(auth.isLoggedIn ? "Đăng lên kho ngay" : "Gửi chờ duyệt")
                                }
                            }
                            .font(.system(size: 15, weight: .bold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(VSTheme.accent)
                            .foregroundColor(VSTheme.pillText)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                            .shadow(color: VSTheme.accent.opacity(0.45), radius: 10, x: 0, y: 3)
                        }
                        .disabled(isUploading || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || draftItems.isEmpty)
                        .opacity((isUploading || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || draftItems.isEmpty) ? 0.48 : 1)
                    }
                    .padding(16)
                    .vsGlassCard(cornerRadius: 22)
                    .padding(14)
                }
            }
            .navigationBarTitle(auth.isLoggedIn ? "Đăng Code (Admin)" : "Gửi Code Lên Kho", displayMode: .inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Huỷ") {
                        if !isUploading {
                            presentationMode.wrappedValue.dismiss()
                        }
                    }
                    .foregroundColor(VSTheme.accent)
                }
            }
            .sheet(item: $activePicker) { pickerKind in
                switch pickerKind {
                case .sampleVideo:
                    CompatMediaPicker(mode: .singleVideo, maxCount: 1) { picked in
                        if let vid = picked.first {
                            sampleVideoDraft = vid
                        }
                    }
                case .codeImagesAndVideos:
                    CompatMediaPicker(mode: .imagesAndVideos, maxCount: 30) { picked in
                        draftItems.append(contentsOf: picked)
                    }
                case .vspackFilesOnly:
                    CompatDocumentPicker(allowsMultiple: true, rejectImagesAndVideos: true) { pickedFiles, rejectedCount in
                        if !pickedFiles.isEmpty {
                            draftItems.append(contentsOf: pickedFiles)
                        }
                        if rejectedCount > 0 {
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                                alertNotice = AlertNotice(
                                    message: "Mục VSPack chỉ cho phép tải lên tệp File (.vspack, .zip...), không được phép tải ảnh!"
                                )
                            }
                        }
                    }
                }
            }
            .alert(item: $alertNotice) { notice in
                Alert(
                    title: Text("Thông báo"),
                    message: Text(notice.message),
                    dismissButton: .default(Text("OK")) {
                        notice.onDismiss?()
                    }
                )
            }
        }
        .compatTint(VSTheme.accent)
    }

    private var sampleVideoSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 5) {
                Image(systemName: "film.fill")
                    .font(.system(size: 12))
                    .foregroundColor(VSTheme.amber)
                Text("Video mẫu (Hiển thị đầu tiên khi bấm vào)")
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundColor(VSTheme.accent)
            }

            if let sample = sampleVideoDraft {
                VStack(spacing: 8) {
                    if let localURL = sample.localVideoURL {
                        InlineVideoPlayerView(url: localURL, autoPlay: false, loop: true)
                            .frame(height: 175)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    HStack {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(VSTheme.green)
                        Text(String(format: "%@ (%.1f MB)", sample.filename, Double(sample.data.count) / 1_048_576.0))
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        Spacer()
                        Button {
                            activePicker = .sampleVideo
                        } label: {
                            Text("Đổi")
                                .font(.system(size: 11.5, weight: .bold))
                                .foregroundColor(VSTheme.accent)
                        }
                        Button {
                            sampleVideoDraft = nil
                        } label: {
                            Text("Xoá")
                                .font(.system(size: 11.5, weight: .bold))
                                .foregroundColor(.red)
                        }
                    }
                }
                .padding(10)
                .background(VSTheme.cardBottom.opacity(0.8))
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(VSTheme.accent.opacity(0.5), lineWidth: 1))
            } else {
                Button {
                    activePicker = .sampleVideo
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "video.badge.plus")
                            .font(.system(size: 15, weight: .bold))
                        Text("Chọn Video mẫu xem trước hiệu ứng")
                            .font(.system(size: 12.5, weight: .bold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(VSTheme.cardTop.opacity(0.75))
                    .foregroundColor(VSTheme.amber)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(VSTheme.amber.opacity(0.5), lineWidth: 1)
                    )
                }
            }
        }
    }

    @ViewBuilder
    private var payloadSection: some View {
        VStack(alignment: .leading, spacing: 9) {
            if category == .vspack {
                Text("Tệp VSPack / File * (Chỉ nhận File, không nhận ảnh)")
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundColor(VSTheme.green)

                Button {
                    activePicker = .vspackFilesOnly
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "folder.fill.badge.plus")
                            .font(.system(size: 15, weight: .bold))
                        Text("Chọn tệp VSPack / File từ Tệp (Files)")
                            .font(.system(size: 13, weight: .bold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(VSTheme.green.opacity(0.2))
                    .foregroundColor(VSTheme.green)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(VSTheme.green.opacity(0.6), lineWidth: 1)
                    )
                }
            } else {
                Text("Ảnh QR hoặc Video Code * (Chỉ VSPack mới up được File)")
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundColor(VSTheme.accent)

                Button {
                    activePicker = .codeImagesAndVideos
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "photo.on.rectangle.angled")
                            .font(.system(size: 15, weight: .bold))
                        Text("Chọn Ảnh QR & Video Code")
                            .font(.system(size: 13, weight: .bold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(VSTheme.cardTop.opacity(0.82))
                    .foregroundColor(VSTheme.accent)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(VSTheme.border, lineWidth: 1)
                    )
                }
            }
        }
    }

    private var draftPreviewStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(draftItems) { item in
                    ZStack(alignment: .topTrailing) {
                        if let uiImg = item.previewImage {
                            ZStack(alignment: .bottomLeading) {
                                Image(uiImage: uiImg)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 80, height: 80)
                                    .clipShape(RoundedRectangle(cornerRadius: 11))

                                if item.kind == .video {
                                    HStack(spacing: 2) {
                                        Image(systemName: "play.fill")
                                            .font(.system(size: 7))
                                        Text("VID")
                                            .font(.system(size: 8, weight: .heavy))
                                    }
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 2)
                                    .background(Color.black.opacity(0.75))
                                    .foregroundColor(VSTheme.accent)
                                    .clipShape(Capsule())
                                    .padding(4)
                                }
                            }
                        } else {
                            VStack(spacing: 4) {
                                Image(systemName: item.kind == .video ? "video.fill" : "shippingbox.fill")
                                    .font(.title3)
                                    .foregroundColor(item.kind == .video ? VSTheme.accent : VSTheme.green)
                                Text(item.filename)
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundColor(.white)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.center)
                            }
                            .frame(width: 80, height: 80)
                            .padding(4)
                            .background(VSTheme.cardBottom.opacity(0.85))
                            .clipShape(RoundedRectangle(cornerRadius: 11))
                            .overlay(RoundedRectangle(cornerRadius: 11).stroke(VSTheme.border.opacity(0.6), lineWidth: 1))
                        }

                        Button {
                            draftItems.removeAll { $0.id == item.id }
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(.red)
                                .background(Color.white.clipShape(Circle()))
                        }
                        .offset(x: 4, y: -4)
                    }
                }
            }
            .padding(.vertical, 4)
        }
    }

    private func switchCategory(to newCat: CodeCategory) {
        let wasVSPack = (category == .vspack)
        let nowVSPack = (newCat == .vspack)
        category = newCat

        if wasVSPack != nowVSPack && !draftItems.isEmpty {
            if nowVSPack {
                draftItems.removeAll { $0.kind != .file }
            } else {
                draftItems.removeAll { $0.kind == .file }
            }
        }
    }

    private func startUpload() {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty, !draftItems.isEmpty, !isUploading else { return }

        isUploading = true
        if let sample = sampleVideoDraft {
            progressText = "Đang tải Video mẫu..."
            APIService.uploadFile(item: sample) { res in
                switch res {
                case .success(let uploadedSample):
                    uploadPayloadNext(index: 0, cleanName: cleanName, sampleVideoURL: uploadedSample.url, uploadedItems: [])
                case .failure(let err):
                    isUploading = false
                    progressText = ""
                    alertNotice = AlertNotice(message: "Lỗi tải Video mẫu: \(err.localizedDescription)")
                }
            }
        } else {
            uploadPayloadNext(index: 0, cleanName: cleanName, sampleVideoURL: nil, uploadedItems: [])
        }
    }

    private func uploadPayloadNext(
        index: Int,
        cleanName: String,
        sampleVideoURL: String?,
        uploadedItems: [PackMediaItem]
    ) {
        if index >= draftItems.count {
            progressText = "Đang lưu bộ code..."
            APIService.submitPack(
                name: cleanName,
                category: category.rawValue,
                author: authorName.trimmingCharacters(in: .whitespacesAndNewlines),
                sampleVideoURL: sampleVideoURL,
                items: uploadedItems,
                adminUser: auth.isLoggedIn ? auth.username : nil,
                adminPass: auth.isLoggedIn ? auth.password : nil
            ) { result in
                isUploading = false
                progressText = ""
                switch result {
                case .success:
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    let msg = auth.isLoggedIn
                        ? "Đã đăng \"\(cleanName)\" vào mục \(category.rawValue)!"
                        : "Đã gửi \"\(cleanName)\" thành công! Vui lòng chờ Admin duyệt."
                    alertNotice = AlertNotice(message: msg) {
                        onFinished()
                        presentationMode.wrappedValue.dismiss()
                    }
                case .failure(let err):
                    alertNotice = AlertNotice(message: err.localizedDescription)
                }
            }
            return
        }

        progressText = "Đang tải \(index + 1)/\(draftItems.count)..."
        APIService.uploadFile(item: draftItems[index]) { result in
            switch result {
            case .success(let mediaItem):
                var next = uploadedItems
                next.append(mediaItem)
                uploadPayloadNext(
                    index: index + 1,
                    cleanName: cleanName,
                    sampleVideoURL: sampleVideoURL,
                    uploadedItems: next
                )
            case .failure(let err):
                isUploading = false
                progressText = ""
                alertNotice = AlertNotice(message: err.localizedDescription)
            }
        }
    }
}
