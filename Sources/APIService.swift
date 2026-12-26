import Foundation
import Combine

enum ServerConfig {
    static let baseURL = "https://videostar-store-hson.vercel.app"
}

final class AuthSession: ObservableObject {
    @Published var isLoggedIn: Bool = false
    @Published var username: String = ""
    @Published var password: String = ""

    private let userKey = "vsstore_admin_u"
    private let passKey = "vsstore_admin_p"

    init() {
        let savedUser = UserDefaults.standard.string(forKey: userKey) ?? ""
        let savedPass = UserDefaults.standard.string(forKey: passKey) ?? ""
        if !savedUser.isEmpty && !savedPass.isEmpty {
            self.username = savedUser
            self.password = savedPass
            self.isLoggedIn = true
        }
    }

    func login(user: String, pass: String, completion: @escaping (Bool) -> Void) {
        guard let url = URL(string: "\(ServerConfig.baseURL)/api/login") else {
            DispatchQueue.main.async { completion(false) }
            return
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: [
            "username": user,
            "password": pass
        ])

        URLSession.shared.dataTask(with: req) { [weak self] _, resp, _ in
            let ok = (resp as? HTTPURLResponse)?.statusCode == 200
            DispatchQueue.main.async {
                if ok, let self = self {
                    self.username = user
                    self.password = pass
                    self.isLoggedIn = true
                    UserDefaults.standard.set(user, forKey: self.userKey)
                    UserDefaults.standard.set(pass, forKey: self.passKey)
                }
                completion(ok)
            }
        }.resume()
    }

    func logout() {
        username = ""
        password = ""
        isLoggedIn = false
        UserDefaults.standard.removeObject(forKey: userKey)
        UserDefaults.standard.removeObject(forKey: passKey)
    }
}

enum APIService {
    private static let uploadSession: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 180
        cfg.timeoutIntervalForResource = 600
        return URLSession(configuration: cfg)
    }()

    private static func makeError(_ message: String, code: Int = 500) -> NSError {
        NSError(domain: "VideoStarStore", code: code, userInfo: [NSLocalizedDescriptionKey: message])
    }

    static func fetchApprovedCodes(completion: @escaping (Result<[CodePack], Error>) -> Void) {
        let ts = Int(Date().timeIntervalSince1970 * 1000)
        guard let url = URL(string: "\(ServerConfig.baseURL)/api/codes?t=\(ts)") else {
            DispatchQueue.main.async { completion(.success([])) }
            return
        }
        var req = URLRequest(url: url)
        req.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData

        URLSession.shared.dataTask(with: req) { data, _, err in
            DispatchQueue.main.async {
                if let err = err {
                    completion(.failure(err))
                    return
                }
                guard let data = data else {
                    completion(.success([]))
                    return
                }
                do {
                    let decoded = try JSONDecoder().decode([CodePack].self, from: data)
                    completion(.success(decoded))
                } catch {
                    completion(.failure(error))
                }
            }
        }.resume()
    }

    static func fetchPendingCodes(user: String, pass: String, completion: @escaping (Result<[CodePack], Error>) -> Void) {
        let ts = Int(Date().timeIntervalSince1970 * 1000)
        guard let url = URL(string: "\(ServerConfig.baseURL)/api/codes?status=pending&t=\(ts)") else {
            DispatchQueue.main.async { completion(.success([])) }
            return
        }
        var req = URLRequest(url: url)
        req.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        req.setValue(user, forHTTPHeaderField: "x-admin-user")
        req.setValue(pass, forHTTPHeaderField: "x-admin-pass")

        URLSession.shared.dataTask(with: req) { data, resp, err in
            DispatchQueue.main.async {
                if let err = err {
                    completion(.failure(err))
                    return
                }
                if let http = resp as? HTTPURLResponse, http.statusCode == 401 {
                    completion(.failure(makeError("Phiên đăng nhập không hợp lệ", code: 401)))
                    return
                }
                guard let data = data else {
                    completion(.success([]))
                    return
                }
                do {
                    let decoded = try JSONDecoder().decode([CodePack].self, from: data)
                    completion(.success(decoded))
                } catch {
                    completion(.failure(error))
                }
            }
        }.resume()
    }

    // 3-Tier Unstoppable Large File Uploader:
    // 1) Direct Catbox CDN (up to 200 MB, zero serverless limit)
    // 2) Direct Pomf2 CDN failover (up to 1 GB)
    // 3) Chunked Server Proxy failover (3 MB chunks)
    static func uploadFile(item: UploadDraftItem, completion: @escaping (Result<PackMediaItem, Error>) -> Void) {
        uploadDirectCatbox(item: item) { catRes in
            switch catRes {
            case .success(let remoteURL):
                DispatchQueue.main.async {
                    completion(.success(PackMediaItem(url: remoteURL, filename: item.filename, kind: item.kind)))
                }
            case .failure:
                uploadDirectPomf2(item: item) { pomfRes in
                    switch pomfRes {
                    case .success(let remoteURL):
                        DispatchQueue.main.async {
                            completion(.success(PackMediaItem(url: remoteURL, filename: item.filename, kind: item.kind)))
                        }
                    case .failure:
                        uploadViaChunkedServer(item: item) { srvRes in
                            DispatchQueue.main.async {
                                switch srvRes {
                                case .success(let remoteURL):
                                    completion(.success(PackMediaItem(url: remoteURL, filename: item.filename, kind: item.kind)))
                                case .failure(let err):
                                    completion(.failure(err))
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private static func safeUploadName(_ raw: String) -> String {
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-")
        let cleaned = raw.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" }
        let str = String(cleaned)
        return str.isEmpty ? "file_\(Int(Date().timeIntervalSince1970)).bin" : str
    }

    private static func uploadDirectCatbox(item: UploadDraftItem, completion: @escaping (Result<String, Error>) -> Void) {
        guard let url = URL(string: "https://catbox.moe/user/api.php") else {
            completion(.failure(URLError(.badURL)))
            return
        }
        let boundary = "Boundary-\(UUID().uuidString)"
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        req.setValue("VideoStarStore-iOS/2.0", forHTTPHeaderField: "User-Agent")

        let safeName = safeUploadName(item.filename)
        var body = Data()
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"reqtype\"\r\n\r\nfileupload\r\n".data(using: .utf8)!)
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"fileToUpload\"; filename=\"\(safeName)\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: \(item.mimeType)\r\n\r\n".data(using: .utf8)!)
        body.append(item.data)
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)

        uploadSession.uploadTask(with: req, from: body) { data, resp, err in
            if let err = err {
                completion(.failure(err))
                return
            }
            guard let http = resp as? HTTPURLResponse, http.statusCode == 200,
                  let data = data,
                  let text = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
                  text.hasPrefix("https://") else {
                completion(.failure(makeError("Catbox upload failed")))
                return
            }
            completion(.success(text))
        }.resume()
    }

    private static func uploadDirectPomf2(item: UploadDraftItem, completion: @escaping (Result<String, Error>) -> Void) {
        guard let url = URL(string: "https://pomf2.lain.la/upload.php") else {
            completion(.failure(URLError(.badURL)))
            return
        }
        let boundary = "Boundary-\(UUID().uuidString)"
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        req.setValue("VideoStarStore-iOS/2.0", forHTTPHeaderField: "User-Agent")

        let safeName = safeUploadName(item.filename)
        let needEnvelope = (item.kind == .file)
        let uploadName = needEnvelope ? "pack.bin" : safeName
        var payloadBytes = Data()
        if needEnvelope {
            payloadBytes.append("VSPKRAW1".data(using: .utf8)!)
        }
        payloadBytes.append(item.data)

        var body = Data()
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"files[]\"; filename=\"\(uploadName)\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: \(needEnvelope ? "application/octet-stream" : item.mimeType)\r\n\r\n".data(using: .utf8)!)
        body.append(payloadBytes)
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)

        uploadSession.uploadTask(with: req, from: body) { data, resp, err in
            if let err = err {
                completion(.failure(err))
                return
            }
            guard let http = resp as? HTTPURLResponse, http.statusCode == 200,
                  let data = data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let files = json["files"] as? [[String: Any]],
                  let remoteURL = files.first?["url"] as? String,
                  remoteURL.hasPrefix("https://") else {
                completion(.failure(makeError("Pomf2 upload failed")))
                return
            }
            completion(.success(remoteURL))
        }.resume()
    }

    private static func uploadViaChunkedServer(item: UploadDraftItem, completion: @escaping (Result<String, Error>) -> Void) {
        let chunkSize = 3 * 1024 * 1024
        let safeName = safeUploadName(item.filename)
        let encodedName = safeName.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "file.bin"

        if item.data.count <= chunkSize {
            guard let url = URL(string: "\(ServerConfig.baseURL)/api/upload?filename=\(encodedName)") else {
                completion(.failure(URLError(.badURL)))
                return
            }
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.setValue(item.mimeType, forHTTPHeaderField: "Content-Type")

            uploadSession.uploadTask(with: req, from: item.data) { data, resp, err in
                if let err = err {
                    completion(.failure(err))
                    return
                }
                guard let http = resp as? HTTPURLResponse, http.statusCode == 200,
                      let data = data,
                      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let fileURL = json["url"] as? String else {
                    let serverMsg = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }?["error"] as? String
                    completion(.failure(makeError(serverMsg ?? "Không tải được tệp lên máy chủ")))
                    return
                }
                completion(.success(fileURL))
            }.resume()
            return
        }

        let totalChunks = Int(ceil(Double(item.data.count) / Double(chunkSize)))
        let uploadId = "\(Int(Date().timeIntervalSince1970))_\(Int.random(in: 10000...99999))"

        func sendChunk(_ index: Int) {
            let start = index * chunkSize
            let end = min(item.data.count, (index + 1) * chunkSize)
            let slice = item.data.subdata(in: start..<end)

            guard let url = URL(string: "\(ServerConfig.baseURL)/api/upload?filename=\(encodedName)&uploadId=\(uploadId)&chunk=\(index)&total=\(totalChunks)") else {
                completion(.failure(URLError(.badURL)))
                return
            }
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.setValue(item.mimeType, forHTTPHeaderField: "Content-Type")

            uploadSession.uploadTask(with: req, from: slice) { data, resp, err in
                if let err = err {
                    completion(.failure(err))
                    return
                }
                guard let http = resp as? HTTPURLResponse, http.statusCode == 200,
                      let data = data,
                      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                    completion(.failure(makeError("Lỗi tải mảnh \(index + 1)/\(totalChunks)")))
                    return
                }
                if index < totalChunks - 1 {
                    sendChunk(index + 1)
                } else if let fileURL = json["url"] as? String {
                    completion(.success(fileURL))
                } else {
                    completion(.failure(makeError("Máy chủ không trả về URL tệp sau khi ghép mảnh")))
                }
            }.resume()
        }

        sendChunk(0)
    }

    static func submitPack(
        name: String,
        category: String,
        author: String,
        sampleVideoURL: String?,
        items: [PackMediaItem],
        adminUser: String?,
        adminPass: String?,
        completion: @escaping (Result<CodePack, Error>) -> Void
    ) {
        guard let url = URL(string: "\(ServerConfig.baseURL)/api/codes") else {
            DispatchQueue.main.async { completion(.failure(URLError(.badURL))) }
            return
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let u = adminUser, let p = adminPass, !u.isEmpty, !p.isEmpty {
            req.setValue(u, forHTTPHeaderField: "x-admin-user")
            req.setValue(p, forHTTPHeaderField: "x-admin-pass")
        }

        let itemDicts: [[String: String]] = items.map {
            ["url": $0.url, "filename": $0.filename, "kind": $0.kind.rawValue]
        }
        var payload: [String: Any] = [
            "name": name,
            "category": category,
            "author": author,
            "items": itemDicts,
            "images": items.map { $0.url }
        ]
        if let sv = sampleVideoURL, !sv.isEmpty {
            payload["sampleVideo"] = sv
        }
        req.httpBody = try? JSONSerialization.data(withJSONObject: payload)

        URLSession.shared.dataTask(with: req) { data, resp, err in
            DispatchQueue.main.async {
                if let err = err {
                    completion(.failure(err))
                    return
                }
                if let http = resp as? HTTPURLResponse, (200...201).contains(http.statusCode),
                   let data = data,
                   let decoded = try? JSONDecoder().decode(CodePack.self, from: data) {
                    completion(.success(decoded))
                } else {
                    let msg = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }?["error"] as? String
                    completion(.failure(makeError(msg ?? "Lưu thông tin bộ code thất bại", code: 400)))
                }
            }
        }.resume()
    }

    static func approvePack(
        id: String,
        name: String,
        category: String,
        user: String,
        pass: String,
        completion: @escaping (Result<CodePack, Error>) -> Void
    ) {
        guard let url = URL(string: "\(ServerConfig.baseURL)/api/codes") else {
            DispatchQueue.main.async { completion(.failure(URLError(.badURL))) }
            return
        }
        var req = URLRequest(url: url)
        req.httpMethod = "PATCH"
        req.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(user, forHTTPHeaderField: "x-admin-user")
        req.setValue(pass, forHTTPHeaderField: "x-admin-pass")
        req.httpBody = try? JSONSerialization.data(withJSONObject: [
            "id": id,
            "action": "approve",
            "name": name,
            "category": category
        ])

        URLSession.shared.dataTask(with: req) { data, resp, err in
            DispatchQueue.main.async {
                if let err = err {
                    completion(.failure(err))
                    return
                }
                if let http = resp as? HTTPURLResponse, http.statusCode == 200,
                   let data = data,
                   let decoded = try? JSONDecoder().decode(CodePack.self, from: data) {
                    completion(.success(decoded))
                } else {
                    let msg = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }?["error"] as? String
                    completion(.failure(makeError(msg ?? "Không thể duyệt bài", code: 400)))
                }
            }
        }.resume()
    }

    static func deletePack(id: String, user: String, pass: String, completion: @escaping (Bool) -> Void) {
        let encoded = id.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? id
        guard let url = URL(string: "\(ServerConfig.baseURL)/api/codes?id=\(encoded)") else {
            DispatchQueue.main.async { completion(false) }
            return
        }
        var req = URLRequest(url: url)
        req.httpMethod = "DELETE"
        req.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        req.setValue(user, forHTTPHeaderField: "x-admin-user")
        req.setValue(pass, forHTTPHeaderField: "x-admin-pass")

        URLSession.shared.dataTask(with: req) { _, resp, _ in
            let ok = (resp as? HTTPURLResponse)?.statusCode == 200
            DispatchQueue.main.async { completion(ok) }
        }.resume()
    }

    static func migrateLegacyData(user: String, pass: String, completion: @escaping (String) -> Void) {
        guard let url = URL(string: "\(ServerConfig.baseURL)/api/migrate") else {
            DispatchQueue.main.async { completion("Lỗi đường dẫn máy chủ") }
            return
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        req.setValue(user, forHTTPHeaderField: "x-admin-user")
        req.setValue(pass, forHTTPHeaderField: "x-admin-pass")

        URLSession.shared.dataTask(with: req) { data, _, err in
            DispatchQueue.main.async {
                if let err = err {
                    completion("Lỗi kết nối: \(err.localizedDescription)")
                    return
                }
                if let data = data,
                   let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let msg = json["message"] as? String {
                    completion(msg)
                } else {
                    completion("Đã kiểm tra kho dữ liệu cũ.")
                }
            }
        }.resume()
    }
}
