import AuthenticationServices
import HeadroomKit
import Observation
import Security
import SwiftUI

/// Fill both in to turn WHOOP on. See docs/whoop.md. The client secret belongs on the server, never here.
enum WhoopConfig {
    static let clientID = ""
    static let server = ""
    static var isReady: Bool { !clientID.isEmpty && !server.isEmpty }
}

@MainActor @Observable
final class Whoop {
    private(set) var isConnected: Bool
    private(set) var today: WhoopRecovery?
    private(set) var problem: String?

    struct Tokens: Codable, Sendable { var access: String; var refresh: String; var expires: Date }
    private struct TokenReply: Decodable { var access_token: String; var refresh_token: String; var expires_in: Double }
    private enum Failure: Error { case signedOut, unexpected }

    @ObservationIgnored private var loading: Task<Void, Never>?

    init(demo: WhoopRecovery? = nil) {
        today = demo
        isConnected = demo != nil || Keychain.read() != nil
    }

    func connect(using session: WebAuthenticationSession) async {
        problem = nil
        let state = UUID().uuidString
        var url = URLComponents(string: "https://api.prod.whoop.com/oauth/oauth2/auth")!
        url.queryItems = [
            .init(name: "response_type", value: "code"), .init(name: "client_id", value: WhoopConfig.clientID),
            .init(name: "redirect_uri", value: WhoopConfig.server + "/api/callback"),
            .init(name: "scope", value: "read:recovery offline"), .init(name: "state", value: state),
        ]
        do {
            let result = try await session.authenticate(using: url.url!, callbackURLScheme: "headroom")
            let items = URLComponents(url: result, resolvingAgainstBaseURL: false)?.queryItems ?? []
            guard items.first(where: { $0.name == "state" })?.value == state,
                  let code = items.first(where: { $0.name == "code" })?.value else { throw Failure.unexpected }
            try await requestTokens(["code": code])
            isConnected = true
            await refresh()
        } catch ASWebAuthenticationSessionError.canceledLogin {
        } catch {
            problem = "WHOOP sign-in didn't finish. Check your connection and try again."
        }
    }

    func disconnect() {
        Keychain.delete()
        isConnected = false
        today = nil
        problem = nil
    }

    /// Loads today's score. WHOOP cancels a refresh token once it is used, so only one request runs at a time.
    func refresh() async {
        guard isConnected, WhoopConfig.isReady else { return }
        if let loading { return await loading.value }
        let task = Task { await load() }
        loading = task
        await task.value
        loading = nil
    }

    private func load() async {
        if let today, !Calendar.current.isDateInToday(today.date) { self.today = nil }
        do {
            guard var tokens = Keychain.read() else { throw Failure.signedOut }
            if tokens.expires < Date().addingTimeInterval(60) { tokens = try await requestTokens(["refresh_token": tokens.refresh]) }
            var request = URLRequest(url: URL(string: "https://api.prod.whoop.com/developer/v2/recovery?limit=3")!)
            request.setValue("Bearer \(tokens.access)", forHTTPHeaderField: "Authorization")
            let (data, response) = try await URLSession.shared.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode
            if status == 401 { throw Failure.signedOut }
            guard status == 200 else { throw Failure.unexpected }
            today = try WhoopRecovery.today(from: data, now: Date())
            problem = nil
        } catch Failure.signedOut {
            disconnect()
            problem = "WHOOP signed you out. Connect again to keep using your recovery score."
        } catch {
            problem = "Couldn't reach WHOOP. Set your energy yourself for now."
        }
    }

    @discardableResult
    private func requestTokens(_ body: [String: String]) async throws -> Tokens {
        guard let url = URL(string: WhoopConfig.server + "/api/token") else { throw Failure.unexpected }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(body)
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode
        if status == 401 { throw Failure.signedOut }
        guard status == 200 else { throw Failure.unexpected }
        let reply = try JSONDecoder().decode(TokenReply.self, from: data)
        let tokens = Tokens(access: reply.access_token, refresh: reply.refresh_token, expires: Date().addingTimeInterval(reply.expires_in))
        try Keychain.write(tokens)
        return tokens
    }
}

private enum Keychain {
    static var query: [CFString: Any] { [kSecClass: kSecClassGenericPassword, kSecAttrService: "headroom.whoop", kSecAttrAccount: "tokens"] }

    static func read() -> Whoop.Tokens? {
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query.merging([kSecReturnData: true]) { $1 } as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else { return nil }
        return try? JSONDecoder().decode(Whoop.Tokens.self, from: data)
    }

    static func write(_ tokens: Whoop.Tokens) throws {
        let data = try JSONEncoder().encode(tokens)
        delete()
        let item = query.merging([kSecValueData: data, kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]) { $1 }
        let status = SecItemAdd(item as CFDictionary, nil)
        guard status == errSecSuccess else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
    }

    static func delete() { SecItemDelete(query as CFDictionary) }
}

struct WhoopSection: View {
    @Environment(Whoop.self) private var whoop
    @Environment(\.webAuthenticationSession) private var session

    var body: some View {
        if WhoopConfig.isReady || whoop.isConnected {
            Section {
                if whoop.isConnected {
                    LabeledContent("Today's recovery", value: whoop.today.map { "\($0.score)%" } ?? "Not scored yet")
                    Button("Disconnect WHOOP", role: .destructive) { whoop.disconnect() }
                } else {
                    Button("Connect WHOOP") { Task { await whoop.connect(using: session) } }
                }
                if let problem = whoop.problem { Text(problem).font(.footnote).foregroundStyle(Color.plateRed) }
            } header: { Text("WHOOP") } footer: {
                Text("Your recovery score fills in your energy before each workout. A red score takes a set off longer exercises and holds your weights.")
            }
        }
    }
}
