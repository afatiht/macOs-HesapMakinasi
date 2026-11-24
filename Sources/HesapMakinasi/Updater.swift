import AppKit
import CryptoKit
import HesapCore

/// Özel (private) depo için GitHub erişim anahtarını saklar.
/// Anahtar yalnızca bu kullanıcının okuyabildiği bir dosyada tutulur.
enum UpdateToken {
    private static var fileURL: URL? {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        return base.appendingPathComponent("HesapMakinasi", isDirectory: true).appendingPathComponent("guncelleme-anahtari")
    }

    static func load() -> String? {
        guard let url = fileURL, let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        let token = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return token.isEmpty ? nil : token
    }

    static func save(_ token: String?) {
        guard let url = fileURL else { return }
        let trimmed = token?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if trimmed.isEmpty {
            try? FileManager.default.removeItem(at: url)
            return
        }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        FileManager.default.createFile(
            atPath: url.path,
            contents: trimmed.data(using: .utf8),
            attributes: [.posixPermissions: 0o600]
        )
    }
}

/// GitHub Releases üzerinden otomatik güncelleme.
///
/// 1. Depodaki en son sürüm sorulur (`releases/latest`).
/// 2. Kurulu sürümden yeniyse DMG indirilir ve SHA-256 özeti doğrulanır.
/// 3. DMG bağlanır; içindeki uygulamanın kimliği, sürümü ve imzası denetlenip
///    kurulu uygulamanın yanındaki geçici bir klasöre kopyalanır.
/// 4. Hesap makinesi kullanılmıyorken küçük bir betik eski paketi yenisiyle değiştirip
///    uygulamayı yeniden başlatır.
final class Updater: NSObject, URLSessionTaskDelegate {
    enum State: Equatable {
        case idle
        case checking
        case upToDate
        case downloading(String)
        /// Yeni sürüm indirildi, uygun olunca kurulacak.
        case ready(String)
        /// Yeni sürüm var ama kendiliğinden kurulamıyor (ör. uygulama Uygulamalar klasöründe değil).
        case manual(version: String, reason: String)
        case failed(String)
    }

    static let repository = "afatiht/macOs-HesapMakinasi"

    private struct Release: Decodable {
        struct Asset: Decodable {
            let name: String
            let url: String
            let browser_download_url: String
            let digest: String?
        }

        let tag_name: String
        let html_url: String?
        let assets: [Asset]
    }

    private struct UpdateError: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    private struct Staged {
        let version: String
        let app: URL
        let directory: URL
    }

    private let settings: AppSettings
    private(set) var state: State = .idle {
        didSet {
            DebugLog.write("güncelleme: \(state)")
            onChange?()
        }
    }
    private(set) var lastCheck: Date?
    private(set) var releasePage: URL?

    /// Hesap makinesi şu an kullanılıyor mu (kullanılıyorsa kurulum ertelenir).
    var isBusy: () -> Bool = { false }
    var onChange: (() -> Void)?
    /// Kullanıcının elle başlattığı denetim sonuçlandığında (ya da indirme başladığında) çağrılır.
    var onUserCheckResult: ((State) -> Void)?
    private var reportToUser = false

    private lazy var session = URLSession(configuration: .ephemeral, delegate: self, delegateQueue: .main)
    private var checkTimer: Timer?
    private var installTimer: Timer?
    private var working = false
    private var staged: Staged?

    init(settings: AppSettings) {
        self.settings = settings
        super.init()
    }

    // MARK: Sürüm bilgisi

    var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    /// Menüde gösterilecek durum metni.
    var statusText: String {
        switch state {
        case .idle:
            return settings.autoUpdate ? "Henüz denetlenmedi" : "Otomatik güncelleme kapalı"
        case .checking:
            return "Denetleniyor…"
        case .upToDate:
            guard let lastCheck else { return "Güncel" }
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "tr_TR")
            formatter.dateFormat = "d MMM HH:mm"
            return "Güncel  ·  son denetim " + formatter.string(from: lastCheck)
        case .downloading(let version):
            return "\(version) indiriliyor…"
        case .ready(let version):
            return "\(version) hazır, kullanılmadığı anda kurulacak"
        case .manual(let version, let reason):
            return "\(version) yayımlandı  ·  \(reason)"
        case .failed(let message):
            return message
        }
    }

    var readyVersion: String? {
        if case .ready(let version) = state { return version }
        return nil
    }

    // MARK: Zamanlama

    /// Sınama için: yalnızca bu bilgisayardaki (127.0.0.1) bir adres sürüm kaynağı olarak verilebilir.
    private var testFeedURL: URL? {
        guard let text = settings.defaults.string(forKey: "updateFeedURL"), let url = URL(string: text) else {
            return nil
        }
        return url.host == "127.0.0.1" || url.host == "localhost" ? url : nil
    }

    private var feedURL: URL {
        testFeedURL ?? URL(string: "https://api.github.com/repos/\(Self.repository)/releases/latest")!
    }

    func start() {
        cleanUpLeftovers()
        let testing = testFeedURL != nil
        DispatchQueue.main.asyncAfter(deadline: .now() + (testing ? 2 : 20)) { [weak self] in
            self?.check(userInitiated: false)
        }
        checkTimer = Timer.scheduledTimer(withTimeInterval: 3 * 3600, repeats: true) { [weak self] _ in
            self?.check(userInitiated: false)
        }
        installTimer = Timer.scheduledTimer(withTimeInterval: testing ? 2 : 20, repeats: true) { [weak self] _ in
            self?.installIfIdle()
        }
    }

    // MARK: Denetim

    func check(userInitiated: Bool) {
        guard userInitiated || settings.autoUpdate else { return }
        guard !working else { return }
        if staged != nil {
            installIfIdle(force: userInitiated)
            return
        }
        working = true
        reportToUser = userInitiated
        state = .checking

        var request = URLRequest(url: feedURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("HesapMakinasi/\(currentVersion)", forHTTPHeaderField: "User-Agent")
        if testFeedURL == nil, let token = UpdateToken.load() {
            request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        }
        session.dataTask(with: request) { [weak self] data, response, error in
            self?.handleFeed(data: data, response: response, error: error)
        }.resume()
    }

    private func finish(_ newState: State) {
        working = false
        state = newState
        reportIfNeeded()
    }

    private func reportIfNeeded() {
        guard reportToUser else { return }
        reportToUser = false
        onUserCheckResult?(state)
    }

    private func handleFeed(data: Data?, response: URLResponse?, error: Error?) {
        if let error {
            finish(.failed("Bağlantı kurulamadı: " + error.localizedDescription))
            return
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200, let data else {
            switch status {
            case 404:
                let hasToken = UpdateToken.load() != nil
                finish(.failed(hasToken
                    ? "Sürüm bulunamadı (erişim anahtarını denetleyin)"
                    : "Sürüm bulunamadı  ·  depo özelse erişim anahtarı gerekir"))
            case 401, 403:
                finish(.failed("Erişim reddedildi (anahtar geçersiz ya da istek sınırı doldu)"))
            default:
                finish(.failed("Sunucu yanıtı: \(status)"))
            }
            return
        }
        guard let release = try? JSONDecoder().decode(Release.self, from: data) else {
            finish(.failed("Sürüm bilgisi okunamadı"))
            return
        }

        lastCheck = Date()
        releasePage = release.html_url.flatMap { URL(string: $0) }
        let version = AppVersion.components(release.tag_name).map { String($0) }.joined(separator: ".")
        guard AppVersion.isNewer(release.tag_name, than: currentVersion) else {
            finish(.upToDate)
            return
        }
        guard let asset = release.assets.first(where: { $0.name.lowercased().hasSuffix(".dmg") }) else {
            finish(.failed("\(version) sürümünde DMG bulunamadı"))
            return
        }
        if let reason = installBlocker() {
            finish(.manual(version: version, reason: reason))
            return
        }
        download(asset, version: version)
    }

    // MARK: İndirme

    private func download(_ asset: Release.Asset, version: String) {
        state = .downloading(version)
        reportIfNeeded()
        let token = testFeedURL == nil ? UpdateToken.load() : nil
        // Özel depolarda dosya, API adresinden ve erişim anahtarıyla indirilir.
        guard let url = URL(string: token == nil ? asset.browser_download_url : asset.url) else {
            finish(.failed("İndirme adresi geçersiz"))
            return
        }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 120)
        request.setValue("HesapMakinasi/\(currentVersion)", forHTTPHeaderField: "User-Agent")
        if let token {
            request.setValue("application/octet-stream", forHTTPHeaderField: "Accept")
            request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        }

        let workDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("HesapMakinasi-guncelleme-" + UUID().uuidString, isDirectory: true)
        let dmg = workDirectory.appendingPathComponent("guncelleme.dmg")

        session.downloadTask(with: request) { [weak self] location, response, error in
            guard let self = self else { return }
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard error == nil, status == 200, let location else {
                self.finish(.failed("İndirilemedi: " + (error?.localizedDescription ?? "sunucu yanıtı \(status)")))
                return
            }
            // İndirilen geçici dosya bu blok bitince silinir; hemen taşınır.
            do {
                try FileManager.default.createDirectory(at: workDirectory, withIntermediateDirectories: true)
                try FileManager.default.moveItem(at: location, to: dmg)
            } catch {
                self.finish(.failed("İndirilen dosya kaydedilemedi"))
                return
            }
            DispatchQueue.global(qos: .utility).async {
                let result = Result { try self.stage(dmg: dmg, version: version, digest: asset.digest) }
                try? FileManager.default.removeItem(at: workDirectory)
                DispatchQueue.main.async {
                    switch result {
                    case .success(let staged):
                        self.staged = staged
                        self.finish(.ready(version))
                        self.installIfIdle()
                    case .failure(let error):
                        self.finish(.failed("Güncelleme hazırlanamadı: " + error.localizedDescription))
                    }
                }
            }
        }.resume()
    }

    /// Erişim anahtarı, GitHub'ın yönlendirdiği depolama sunucusuna gönderilmez.
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        var redirected = request
        if request.url?.host != task.originalRequest?.url?.host {
            redirected.setValue(nil, forHTTPHeaderField: "Authorization")
        }
        completionHandler(redirected)
    }

    // MARK: Hazırlama

    /// DMG'yi doğrular ve içindeki uygulamayı kurulu uygulamanın yanına kopyalar. Arka planda çalışır.
    private func stage(dmg: URL, version: String, digest: String?) throws -> Staged {
        let fileManager = FileManager.default
        let data = try Data(contentsOf: dmg)
        guard data.count > 200_000 else {
            throw UpdateError(message: "indirilen dosya eksik")
        }
        if let digest, digest.lowercased().hasPrefix("sha256:") {
            let expected = String(digest.dropFirst("sha256:".count)).lowercased()
            let actual = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
            guard actual == expected else {
                throw UpdateError(message: "dosya özeti uyuşmuyor")
            }
        }

        let mount = dmg.deletingLastPathComponent().appendingPathComponent("mount", isDirectory: true)
        try fileManager.createDirectory(at: mount, withIntermediateDirectories: true)
        try Self.run("/usr/bin/hdiutil", ["attach", dmg.path, "-nobrowse", "-readonly", "-noautoopen", "-mountpoint", mount.path])
        defer {
            _ = try? Self.run("/usr/bin/hdiutil", ["detach", mount.path, "-force"])
        }

        let contents = try fileManager.contentsOfDirectory(at: mount, includingPropertiesForKeys: nil)
        guard let source = contents.first(where: { $0.pathExtension == "app" }) else {
            throw UpdateError(message: "DMG içinde uygulama yok")
        }
        let info = NSDictionary(contentsOf: source.appendingPathComponent("Contents/Info.plist"))
        guard let identifier = info?["CFBundleIdentifier"] as? String, identifier == Bundle.main.bundleIdentifier else {
            throw UpdateError(message: "paket bu uygulamaya ait değil")
        }
        guard let packagedVersion = info?["CFBundleShortVersionString"] as? String,
              AppVersion.isNewer(packagedVersion, than: currentVersion) else {
            throw UpdateError(message: "paketteki sürüm daha yeni değil")
        }

        let destination = Bundle.main.bundleURL
        let directory = destination.deletingLastPathComponent()
            .appendingPathComponent(Self.stagePrefix + String(UUID().uuidString.prefix(8)), isDirectory: true)
        let stagedApp = directory.appendingPathComponent(destination.lastPathComponent)
        do {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            try fileManager.copyItem(at: source, to: stagedApp)
            try Self.run("/usr/bin/codesign", ["--verify", "--deep", "--strict", stagedApp.path])
            _ = try? Self.run("/usr/bin/xattr", ["-dr", "com.apple.quarantine", stagedApp.path])
        } catch {
            try? fileManager.removeItem(at: directory)
            throw error
        }
        return Staged(version: packagedVersion, app: stagedApp, directory: directory)
    }

    private static let stagePrefix = ".HesapMakinasi-guncelleme-"

    @discardableResult
    private static func run(_ tool: String, _ arguments: [String]) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        let output = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            let name = URL(fileURLWithPath: tool).lastPathComponent
            throw UpdateError(message: "\(name) başarısız (\(process.terminationStatus))")
        }
        return output
    }

    /// Uygulama kendini güncelleyemiyorsa nedenini döndürür.
    private func installBlocker() -> String? {
        let bundle = Bundle.main.bundleURL
        guard bundle.pathExtension == "app" else {
            return "uygulama paketi bulunamadı"
        }
        if bundle.path.contains("/AppTranslocation/") || bundle.path.hasPrefix("/Volumes/") {
            return "otomatik kurulum için uygulamayı Uygulamalar klasörüne taşıyın"
        }
        let parent = bundle.deletingLastPathComponent().path
        guard FileManager.default.isWritableFile(atPath: parent), FileManager.default.isWritableFile(atPath: bundle.path) else {
            return "uygulamanın bulunduğu klasöre yazılamıyor"
        }
        return nil
    }

    /// Önceki bir denemeden kalan geçici klasörleri temizler.
    private func cleanUpLeftovers() {
        let parent = Bundle.main.bundleURL.deletingLastPathComponent()
        guard let items = try? FileManager.default.contentsOfDirectory(at: parent, includingPropertiesForKeys: nil) else {
            return
        }
        for item in items where item.lastPathComponent.hasPrefix(Self.stagePrefix) {
            try? FileManager.default.removeItem(at: item)
        }
    }

    // MARK: Kurulum

    /// İndirilen sürümü kurar ve uygulamayı yeniden başlatır.
    /// - Parameter force: Hesap makinesi kullanılıyor olsa da hemen kur.
    func installIfIdle(force: Bool = false) {
        guard let staged, !working else { return }
        guard force || !isBusy() else { return }
        guard FileManager.default.fileExists(atPath: staged.app.path) else {
            self.staged = nil
            state = .idle
            return
        }

        // Uygulama kapandıktan sonra çalışan betik: eski paketi yenisiyle değiştirir, olmazsa geri alır.
        let script = """
        #!/bin/sh
        PID="$1"; NEW="$2"; DEST="$3"; STAGE="$4"
        i=0
        while kill -0 "$PID" 2>/dev/null && [ "$i" -lt 150 ]; do sleep 0.1; i=$((i+1)); done
        OLD="$DEST.eski.$$"
        if mv "$DEST" "$OLD"; then
          if mv "$NEW" "$DEST"; then rm -rf "$OLD"; else mv "$OLD" "$DEST"; fi
        fi
        rm -rf "$STAGE"
        /usr/bin/open "$DEST"
        rm -f "$0"
        """
        let scriptURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("hesapmakinasi-kur-" + UUID().uuidString + ".sh")
        do {
            try script.write(to: scriptURL, atomically: true, encoding: .utf8)
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/sh")
            process.arguments = [
                scriptURL.path,
                String(ProcessInfo.processInfo.processIdentifier),
                staged.app.path,
                Bundle.main.bundleURL.path,
                staged.directory.path,
            ]
            try process.run()
        } catch {
            state = .failed("Kurulum başlatılamadı: " + error.localizedDescription)
            return
        }
        DebugLog.write("güncelleme: \(staged.version) kuruluyor, uygulama yeniden başlatılacak")
        NSApp.terminate(nil)
    }
}
