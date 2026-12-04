import Foundation

final class AppSettings: ObservableObject {
    static let defaultServer = ""   // vacío: la primera vez se abren los ajustes

    @Published var serverURL: String {
        didSet { UserDefaults.standard.set(serverURL, forKey: Keys.serverURL) }
    }
    @Published var biometricLock: Bool {
        didSet { UserDefaults.standard.set(biometricLock, forKey: Keys.biometricLock) }
    }

    enum Keys {
        static let serverURL = "serverURL"
        static let biometricLock = "biometricLock"
    }

    init() {
        let defaults = UserDefaults.standard
        serverURL = defaults.string(forKey: Keys.serverURL) ?? Self.defaultServer
        biometricLock = defaults.bool(forKey: Keys.biometricLock)
    }

    var url: URL? { Self.normalize(serverURL) }

    /// Acepta "servidor.tailnet.ts.net:8443", "servidor:8787", "100.x.y.z:8787" o una URL completa.
    static func normalize(_ raw: String) -> URL? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if !text.contains("://") { text = defaultScheme(for: text) + "://" + text }
        guard let url = URL(string: text), url.host != nil else { return nil }
        return url
    }

    /// Sin esquema: https para `*.ts.net` (tailscale serve, aunque lleve puerto como :8443)
    /// y dominios completos sin puerto; http para nombres cortos, `.local`, IPs o con puerto.
    private static func defaultScheme(for text: String) -> String {
        guard let probe = URL(string: "http://" + text), let host = probe.host else { return "http" }
        if host.lowercased().hasSuffix(".ts.net") { return "https" }
        if probe.port != nil { return "http" }
        if !host.contains(".") || host.hasSuffix(".local") { return "http" }
        let isIPv4 = host.split(separator: ".").allSatisfy { Int($0) != nil }
        if isIPv4 || host.contains(":") { return "http" }
        return "https"
    }
}
