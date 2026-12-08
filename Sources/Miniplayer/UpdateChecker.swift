import Foundation

/// Asks GitHub once a day whether a newer release exists. It downloads nothing:
/// the menu shows "Update Available" and opens the release page.
final class UpdateChecker {
    struct Release {
        let version: String
        let url: URL
    }

    private(set) var available: Release?
    private var timer: Timer?

    static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    /// "owner/name" from Info.plist.
    static var repository: String? {
        let value = Bundle.main.object(forInfoDictionaryKey: "MPRepository") as? String
        return value?.isEmpty == false ? value : nil
    }

    static var repositoryURL: URL? {
        repository.flatMap { URL(string: "https://github.com/\($0)") }
    }

    func start() {
        guard Self.repository != nil else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [weak self] in self?.check() }
        timer = Timer.scheduledTimer(withTimeInterval: 24 * 60 * 60, repeats: true) { [weak self] _ in self?.check() }
    }

    private func check() {
        guard let repository = Self.repository,
              let url = URL(string: "https://api.github.com/repos/\(repository)/releases/latest") else { return }
        var request = URLRequest(url: url)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Miniplayer/\(Self.currentVersion)", forHTTPHeaderField: "User-Agent")
        URLSession.shared.dataTask(with: request) { [weak self] data, _, _ in
            guard let data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let tag = json["tag_name"] as? String,
                  let page = (json["html_url"] as? String).flatMap(URL.init(string:)) else { return }
            let version = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
            let newer = Self.isNewer(version, than: Self.currentVersion)
            DispatchQueue.main.async {
                self?.available = newer ? Release(version: version, url: page) : nil
            }
        }.resume()
    }

    /// Compares dotted version numbers: 1.10.0 is newer than 1.9.2.
    static func isNewer(_ a: String, than b: String) -> Bool {
        let x = a.split(separator: ".").map { Int($0) ?? 0 }
        let y = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(x.count, y.count) {
            let l = i < x.count ? x[i] : 0
            let r = i < y.count ? y[i] : 0
            if l != r { return l > r }
        }
        return false
    }
}
