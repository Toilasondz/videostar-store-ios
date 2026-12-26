import SwiftUI

enum MainSheetRoute: Identifiable {
    case upload
    case adminLogin
    case adminPanel
    case detail(CodePack)

    var id: String {
        switch self {
        case .upload: return "upload"
        case .adminLogin: return "adminLogin"
        case .adminPanel: return "adminPanel"
        case .detail(let pack): return "detail_\(pack.id)"
        }
    }
}

struct ContentView: View {
    @StateObject private var auth = AuthSession()
    @StateObject private var downloader = DownloadManager()

    @State private var packs: [CodePack] = []
    @State private var searchText: String = ""
    @State private var selectedCategory: CodeCategory? = nil
    @State private var isLoading: Bool = false
    @State private var didInitialLoad: Bool = false
    @State private var activeSheet: MainSheetRoute? = nil

    var filteredPacks: [CodePack] {
        packs.filter { pack in
            let matchCat = (selectedCategory == nil) || (pack.resolvedCategory == selectedCategory)
            let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
            let matchSearch = q.isEmpty
                || pack.name.localizedCaseInsensitiveContains(q)
                || pack.author.localizedCaseInsensitiveContains(q)
            return matchCat && matchSearch
        }
    }

    var body: some View {
        CompatNavigation {
            ZStack {
                MotionPoolBackground(dimOpacity: 0.42)

                SecretGestureHook {
                    openAdminFlow()
                }
                .frame(width: 0, height: 0)

                VStack(spacing: 0) {
                    headerCard
                    searchBar
                    categoryBar

                    if isLoading && packs.isEmpty {
                        Spacer()
                        VStack(spacing: 10) {
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle(tint: VSTheme.accent))
                            Text("Đang tải kho code...")
                                .font(.system(size: 13.5, weight: .medium))
                                .foregroundColor(.white)
                        }
                        .padding(18)
                        .vsGlassCard(cornerRadius: 16)
                        Spacer()
                    } else if filteredPacks.isEmpty {
                        Spacer()
                        VStack(spacing: 10) {
                            Image(systemName: "sparkles.rectangle.stack")
                                .font(.system(size: 30, weight: .semibold))
                                .foregroundColor(VSTheme.accent)
                            Text(packs.isEmpty ? "Chưa có bộ code nào trong kho" : "Không tìm thấy kết quả phù hợp")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(.white.opacity(0.9))
                            if packs.isEmpty {
                                Text("Bấm \"Up Code\" ở góc trên để tải code đầu tiên lên kho!")
                                    .font(.system(size: 12))
                                    .foregroundColor(VSTheme.subtitle)
                            }
                        }
                        .padding(.horizontal, 24)
                        .padding(.vertical, 20)
                        .vsGlassCard(cornerRadius: 18)
                        Spacer()
                    } else {
                        ScrollView {
                            LazyVStack(spacing: 11) {
                                ForEach(filteredPacks) { pack in
                                    packRow(pack)
                                }
                            }
                            .padding(.horizontal, 14)
                            .padding(.top, 8)
                            .padding(.bottom, 30)
                        }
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
                            .shadow(color: Color.black.opacity(0.4), radius: 10, x: 0, y: 4)
                            .padding(.bottom, 22)
                    }
                    .transition(.opacity)
                }
            }
            .compatHideNavBar()
            .onAppear {
                if !didInitialLoad {
                    didInitialLoad = true
                    reloadData()
                }
            }
            .sheet(item: $activeSheet) { route in
                switch route {
                case .upload:
                    UploadSheet(auth: auth) {
                        reloadData()
                    }
                case .adminLogin:
                    AdminLoginSheet(auth: auth) {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                            activeSheet = .adminPanel
                        }
                    }
                case .adminPanel:
                    AdminPanelSheet(auth: auth) {
                        reloadData()
                    }
                case .detail(let pack):
                    PackDetailSheet(pack: pack, downloader: downloader)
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

    private func openAdminFlow() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        if auth.isLoggedIn {
            activeSheet = .adminPanel
        } else {
            activeSheet = .adminLogin
        }
    }

    private var headerCard: some View {
        HStack(spacing: 10) {
            HStack(spacing: 10) {
                if let icon = UIImage(named: "hachiware_icon") {
                    Image(uiImage: icon)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 40, height: 40)
                        .shadow(color: VSTheme.accent.opacity(0.65), radius: 6, x: 0, y: 0)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("VideoStar Code")
                        .font(.system(size: 18.5, weight: .bold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Text("hson x pon")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(VSTheme.accent)
                }
            }
            .contentShape(Rectangle())
            .onLongPressGesture(minimumDuration: 1.5) {
                openAdminFlow()
            }

            Spacer(minLength: 4)

            HStack(spacing: 7) {
                Button {
                    reloadData()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(VSTheme.accent)
                        .frame(width: 30, height: 30)
                        .background(Color.white.opacity(0.10))
                        .clipShape(Circle())
                        .overlay(
                            Circle().stroke(VSTheme.border.opacity(0.7), lineWidth: 1)
                        )
                }
                .disabled(isLoading)

                if auth.isLoggedIn {
                    Button {
                        activeSheet = .adminPanel
                    } label: {
                        Text("Quản trị")
                            .font(.system(size: 12, weight: .bold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(Color.white.opacity(0.14))
                            .foregroundColor(VSTheme.accent)
                            .clipShape(Capsule())
                            .overlay(
                                Capsule().stroke(VSTheme.accent.opacity(0.65), lineWidth: 1)
                            )
                    }
                }

                Button {
                    activeSheet = .upload
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.system(size: 12.5, weight: .bold))
                        Text("Up Code")
                            .font(.system(size: 12, weight: .bold))
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 7)
                    .background(VSTheme.accent)
                    .foregroundColor(VSTheme.pillText)
                    .clipShape(Capsule())
                    .shadow(color: VSTheme.accent.opacity(0.45), radius: 8, x: 0, y: 2)
                }
            }
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 10)
        .vsGlassCard(cornerRadius: 20)
        .padding(.horizontal, 14)
        .padding(.top, 8)
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(VSTheme.accent)

            CompatTextField(placeholder: "Tìm kiếm tên bộ code, tác giả...", text: $searchText)

            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.white.opacity(0.65))
                }
            }
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 10)
        .vsGlassCard(cornerRadius: 14)
        .padding(.horizontal, 14)
        .padding(.top, 10)
    }

    private var categoryBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                categoryChip(title: "Tất cả", icon: "square.grid.2x2", isSelected: selectedCategory == nil) {
                    selectedCategory = nil
                }

                ForEach(CodeCategory.allCases) { cat in
                    categoryChip(title: cat.rawValue, icon: cat.icon, isSelected: selectedCategory == cat) {
                        selectedCategory = cat
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
    }

    private func categoryChip(title: String, icon: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .bold))
                Text(title)
                    .font(.system(size: 12.5, weight: .bold))
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 7.5)
            .background(isSelected ? VSTheme.accent : VSTheme.cardBottom.opacity(0.72))
            .foregroundColor(isSelected ? VSTheme.pillText : .white)
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .stroke(isSelected ? Color.white.opacity(0.55) : VSTheme.border.opacity(0.75), lineWidth: 1)
            )
            .shadow(color: isSelected ? VSTheme.accent.opacity(0.4) : .clear, radius: 6, x: 0, y: 2)
        }
    }

    @ViewBuilder
    private func packThumbnail(_ pack: CodePack) -> some View {
        let cat = pack.resolvedCategory
        ZStack(alignment: .bottomTrailing) {
            if let imgURL = pack.firstPreviewImageURL {
                RemoteImageView(urlString: imgURL, contentMode: .fill) {
                    ZStack {
                        Color.white.opacity(0.08)
                        Image(systemName: cat.icon)
                            .foregroundColor(cat.badgeTint)
                    }
                }
            } else if let vidURL = pack.firstPreviewVideoURL {
                RemoteVideoThumbnailView(urlString: vidURL, contentMode: .fill)
            } else {
                ZStack {
                    Color.white.opacity(0.08)
                    Image(systemName: cat.icon)
                        .font(.system(size: 22, weight: .bold))
                        .foregroundColor(cat.badgeTint)
                }
            }

            if pack.sampleVideo != nil {
                HStack(spacing: 2) {
                    Image(systemName: "play.fill")
                        .font(.system(size: 7, weight: .black))
                    Text("Mẫu")
                        .font(.system(size: 8.5, weight: .heavy))
                }
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(Color.black.opacity(0.78))
                .foregroundColor(VSTheme.accent)
                .clipShape(Capsule())
                .padding(3)
            }
        }
        .frame(width: 62, height: 62)
        .clipShape(RoundedRectangle(cornerRadius: 13))
        .overlay(
            RoundedRectangle(cornerRadius: 13)
                .stroke(VSTheme.accent.opacity(0.42), lineWidth: 1)
        )
    }

    private func packRow(_ pack: CodePack) -> some View {
        let cat = pack.resolvedCategory

        return HStack(spacing: 12) {
            packThumbnail(pack)

            VStack(alignment: .leading, spacing: 4) {
                Text(pack.name)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(.white)
                    .lineLimit(1)

                HStack(spacing: 6) {
                    Text(cat.rawValue)
                        .font(.system(size: 10.5, weight: .bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(cat.badgeTint.opacity(0.24))
                        .foregroundColor(cat.badgeTint)
                        .clipShape(Capsule())

                    if pack.sampleVideo != nil {
                        HStack(spacing: 3) {
                            Image(systemName: "film.fill")
                                .font(.system(size: 9))
                            Text("Video mẫu")
                                .font(.system(size: 10, weight: .bold))
                        }
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(VSTheme.amber.opacity(0.2))
                        .foregroundColor(VSTheme.amber)
                        .clipShape(Capsule())
                    }

                    Text("\(pack.items.count) mục")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(VSTheme.subtitle)
                }

                Text("Đăng bởi: \(pack.author)")
                    .font(.system(size: 11))
                    .foregroundColor(.white.opacity(0.62))
                    .lineLimit(1)
            }

            Spacer(minLength: 6)

            Button {
                downloader.downloadAll(pack: pack)
            } label: {
                if downloader.activePackID == pack.id {
                    HStack(spacing: 5) {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: VSTheme.pillText))
                            .scaleEffect(0.75)
                        Text(downloader.statusText)
                            .font(.system(size: 11.5, weight: .bold))
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(VSTheme.accent.opacity(0.85))
                    .foregroundColor(VSTheme.pillText)
                    .clipShape(Capsule())
                } else {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.down.to.line")
                            .font(.system(size: 11.5, weight: .bold))
                        Text("Tải hết")
                            .font(.system(size: 12.5, weight: .bold))
                    }
                    .padding(.horizontal, 13)
                    .padding(.vertical, 8)
                    .background(VSTheme.accent)
                    .foregroundColor(VSTheme.pillText)
                    .clipShape(Capsule())
                    .shadow(color: VSTheme.accent.opacity(0.45), radius: 8, x: 0, y: 2)
                }
            }
            .disabled(downloader.isBatchBusy)
        }
        .padding(11)
        .vsGlassCard(cornerRadius: 16)
        .contentShape(Rectangle())
        .onTapGesture {
            activeSheet = .detail(pack)
        }
    }

    private func reloadData() {
        isLoading = true
        APIService.fetchApprovedCodes { result in
            isLoading = false
            if case .success(let list) = result {
                packs = list
            }
        }
    }
}
