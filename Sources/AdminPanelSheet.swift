import SwiftUI
import UIKit

enum AdminSubSheet: Identifiable {
    case directUpload
    case inspect(CodePack)

    var id: String {
        switch self {
        case .directUpload: return "directUpload"
        case .inspect(let pack): return "inspect_\(pack.id)"
        }
    }
}

struct AdminPanelSheet: View {
    @ObservedObject var auth: AuthSession
    var onChanged: () -> Void
    @Environment(\.presentationMode) private var presentationMode

    @StateObject private var previewDownloader = DownloadManager()

    @State private var tab: Int = 0
    @State private var pendingList: [CodePack] = []
    @State private var liveList: [CodePack] = []
    @State private var isLoading: Bool = false
    @State private var isMigrating: Bool = false
    @State private var didInitialLoad: Bool = false
    @State private var busyIDs: Set<String> = []
    @State private var subSheet: AdminSubSheet? = nil
    @State private var alertNotice: AlertNotice? = nil

    var body: some View {
        CompatNavigation {
            ZStack {
                MotionPoolBackground(dimOpacity: 0.56)

                VStack(spacing: 11) {
                    Picker("", selection: $tab) {
                        Text("Chờ duyệt (\(pendingList.count))").tag(0)
                        Text("Đã đăng (\(liveList.count))").tag(1)
                    }
                    .pickerStyle(SegmentedPickerStyle())
                    .padding(.horizontal, 16)
                    .padding(.top, 8)

                    HStack(spacing: 8) {
                        Button {
                            subSheet = .directUpload
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "plus.circle.fill")
                                Text("Đăng code trực tiếp")
                                    .font(.system(size: 13.5, weight: .bold))
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(VSTheme.accent)
                            .foregroundColor(VSTheme.pillText)
                            .clipShape(RoundedRectangle(cornerRadius: 13))
                            .shadow(color: VSTheme.accent.opacity(0.4), radius: 8, x: 0, y: 2)
                        }

                        Button {
                            triggerMigration()
                        } label: {
                            HStack(spacing: 4) {
                                if isMigrating {
                                    ProgressView()
                                        .progressViewStyle(CircularProgressViewStyle(tint: VSTheme.accent))
                                        .scaleEffect(0.75)
                                } else {
                                    Image(systemName: "icloud.and.arrow.down")
                                        .font(.system(size: 13, weight: .bold))
                                }
                                Text("Đồng bộ cũ")
                                    .font(.system(size: 12, weight: .bold))
                            }
                            .padding(.horizontal, 11)
                            .frame(height: 42)
                            .background(VSTheme.cardBottom.opacity(0.82))
                            .foregroundColor(VSTheme.accent)
                            .clipShape(RoundedRectangle(cornerRadius: 13))
                            .overlay(
                                RoundedRectangle(cornerRadius: 13)
                                    .stroke(VSTheme.border, lineWidth: 1)
                            )
                        }
                        .disabled(isMigrating)

                        Button {
                            loadAll()
                        } label: {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundColor(VSTheme.accent)
                                .frame(width: 42, height: 42)
                                .background(VSTheme.cardBottom.opacity(0.82))
                                .clipShape(RoundedRectangle(cornerRadius: 13))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 13)
                                        .stroke(VSTheme.border, lineWidth: 1)
                                )
                        }
                        .disabled(isLoading)
                    }
                    .padding(.horizontal, 16)

                    if isLoading && pendingList.isEmpty && liveList.isEmpty {
                        Spacer()
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: VSTheme.accent))
                        Spacer()
                    } else {
                        let items = tab == 0 ? pendingList : liveList
                        if items.isEmpty {
                            Spacer()
                            Text(tab == 0 ? "Không có bài nào đang chờ duyệt" : "Chưa có bài đã đăng")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.white.opacity(0.85))
                                .padding(16)
                                .vsGlassCard(cornerRadius: 14)
                            Spacer()
                        } else {
                            ScrollView {
                                LazyVStack(spacing: 10) {
                                    ForEach(items) { item in
                                        adminItemCard(item, isPending: tab == 0)
                                    }
                                }
                                .padding(.horizontal, 16)
                                .padding(.bottom, 24)
                            }
                        }
                    }
                }
            }
            .navigationBarTitle("Quản trị (\(auth.username))", displayMode: .inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Đóng") {
                        presentationMode.wrappedValue.dismiss()
                    }
                    .foregroundColor(VSTheme.accent)
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Đăng xuất") {
                        auth.logout()
                        presentationMode.wrappedValue.dismiss()
                    }
                    .foregroundColor(.red)
                }
            }
            .onAppear {
                if !didInitialLoad {
                    didInitialLoad = true
                    loadAll()
                }
            }
            .sheet(item: $subSheet) { route in
                switch route {
                case .directUpload:
                    UploadSheet(auth: auth) {
                        loadAll()
                        onChanged()
                    }
                case .inspect(let pack):
                    PackDetailSheet(pack: pack, downloader: previewDownloader)
                }
            }
            .alert(item: $alertNotice) { notice in
                Alert(
                    title: Text("Thông báo"),
                    message: Text(notice.message),
                    dismissButton: .default(Text("Đóng"))
                )
            }
        }
        .compatTint(VSTheme.accent)
    }

    @ViewBuilder
    private func adminThumb(_ item: CodePack) -> some View {
        let cat = item.resolvedCategory
        if let img = item.firstPreviewImageURL {
            RemoteImageView(urlString: img, contentMode: .fill) {
                Color.white.opacity(0.08)
            }
            .frame(width: 54, height: 54)
            .clipShape(RoundedRectangle(cornerRadius: 10))
        } else if let vid = item.firstPreviewVideoURL {
            RemoteVideoThumbnailView(urlString: vid, contentMode: .fill)
                .frame(width: 54, height: 54)
                .clipShape(RoundedRectangle(cornerRadius: 10))
        } else {
            ZStack {
                Color.white.opacity(0.08)
                Image(systemName: cat.icon)
                    .foregroundColor(cat.badgeTint)
            }
            .frame(width: 54, height: 54)
            .clipShape(RoundedRectangle(cornerRadius: 10))
        }
    }

    private func adminItemCard(_ item: CodePack, isPending: Bool) -> some View {
        let isBusy = busyIDs.contains(item.id)

        return HStack(spacing: 11) {
            adminThumb(item)
                .onTapGesture {
                    subSheet = .inspect(item)
                }

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Text(item.name)
                        .font(.system(size: 14.5, weight: .bold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    if item.sampleVideo != nil {
                        Image(systemName: "film.fill")
                            .font(.system(size: 10))
                            .foregroundColor(VSTheme.amber)
                    }
                }
                Text("\(item.category) • \(item.items.count) mục • \(item.author)")
                    .font(.system(size: 11.5))
                    .foregroundColor(VSTheme.subtitle)
                    .lineLimit(1)
            }
            .contentShape(Rectangle())
            .onTapGesture {
                subSheet = .inspect(item)
            }

            Spacer(minLength: 4)

            HStack(spacing: 7) {
                if isPending {
                    // 1-TAP INSTANT APPROVAL — locks item during request and updates state immediately!
                    Button {
                        approveOneTap(item)
                    } label: {
                        HStack(spacing: 4) {
                            if isBusy {
                                ProgressView()
                                    .progressViewStyle(CircularProgressViewStyle(tint: .white))
                                    .scaleEffect(0.75)
                            } else {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 11, weight: .heavy))
                                Text("Duyệt")
                                    .font(.system(size: 12, weight: .bold))
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Color.green)
                        .foregroundColor(.white)
                        .clipShape(Capsule())
                    }
                    .disabled(isBusy)
                }

                Button {
                    deleteOneTap(item)
                } label: {
                    Image(systemName: "trash.fill")
                        .font(.system(size: 12))
                        .padding(8)
                        .background(Color.red.opacity(0.88))
                        .foregroundColor(.white)
                        .clipShape(Circle())
                }
                .disabled(isBusy)
            }
        }
        .padding(10)
        .vsGlassCard(cornerRadius: 15)
    }

    private func approveOneTap(_ item: CodePack) {
        guard !busyIDs.contains(item.id) else { return }
        busyIDs.insert(item.id)

        APIService.approvePack(
            id: item.id,
            name: item.name,
            category: item.category,
            user: auth.username,
            pass: auth.password
        ) { result in
            busyIDs.remove(item.id)
            switch result {
            case .success(let approved):
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                withAnimation(.easeInOut(duration: 0.2)) {
                    pendingList.removeAll { $0.id == item.id }
                    liveList.removeAll { $0.id == item.id }
                    liveList.insert(approved, at: 0)
                }
                onChanged()
            case .failure(let err):
                alertNotice = AlertNotice(message: err.localizedDescription)
            }
        }
    }

    private func deleteOneTap(_ item: CodePack) {
        guard !busyIDs.contains(item.id) else { return }
        busyIDs.insert(item.id)

        APIService.deletePack(
            id: item.id,
            user: auth.username,
            pass: auth.password
        ) { ok in
            busyIDs.remove(item.id)
            if ok {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                withAnimation(.easeInOut(duration: 0.2)) {
                    pendingList.removeAll { $0.id == item.id }
                    liveList.removeAll { $0.id == item.id }
                }
                onChanged()
            } else {
                alertNotice = AlertNotice(message: "Không thể xoá bài này. Vui lòng thử lại.")
            }
        }
    }

    private func triggerMigration() {
        isMigrating = true
        APIService.migrateLegacyData(user: auth.username, pass: auth.password) { msg in
            isMigrating = false
            alertNotice = AlertNotice(message: msg)
            loadAll()
            onChanged()
        }
    }

    private func loadAll() {
        isLoading = true
        let group = DispatchGroup()

        group.enter()
        APIService.fetchPendingCodes(user: auth.username, pass: auth.password) { res in
            if case .success(let list) = res {
                pendingList = list
            }
            group.leave()
        }

        group.enter()
        APIService.fetchApprovedCodes { res in
            if case .success(let list) = res {
                liveList = list
            }
            group.leave()
        }

        group.notify(queue: .main) {
            isLoading = false
        }
    }
}
