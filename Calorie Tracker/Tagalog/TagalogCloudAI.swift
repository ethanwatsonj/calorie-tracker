import Foundation
import Network
import Security

/// Stores the OpenAI API key for Tagalog cloud corrections.
/// Prefer pasting the key in Settings. Optional process env `OPENAI_API_KEY` / `DEW_OPENAI_API_KEY`
/// is read as a fallback when Keychain is empty (useful for local Xcode schemes).
enum DewAPIKeyStore {
    private static let service = "design.ewew.Dew.OpenAI"
    private static let account = "openai-api-key"

    static var hasKey: Bool { !(load() ?? "").isEmpty }

    static func load() -> String? {
        if let keychain = readKeychain(), !keychain.isEmpty {
            return keychain
        }
        if let env = ProcessInfo.processInfo.environment["DEW_OPENAI_API_KEY"], !env.isEmpty {
            return env
        }
        if let env = ProcessInfo.processInfo.environment["OPENAI_API_KEY"], !env.isEmpty {
            return env
        }
        return nil
    }

    static func save(_ key: String) {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        delete()
        guard !trimmed.isEmpty else { return }

        let data = Data(trimmed.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        SecItemAdd(query as CFDictionary, nil)
    }

    static func delete() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
    }

    private static func readKeychain() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }
}

enum TagalogCloudAIError: LocalizedError {
    case killSwitch
    case missingAPIKey
    case offline
    case badResponse
    case http(Int, String)
    case dailyCap

    var errorDescription: String? {
        switch self {
        case .killSwitch:
            return "Cloud AI is off in Settings. You can still practice and self-rate."
        case .missingAPIKey:
            return "Add an OpenAI API key in Settings → Tagalog to get short corrections."
        case .offline:
            return "You're offline. Practice saved without a cloud reply."
        case .badResponse:
            return "Cloud reply couldn't be read."
        case .http(let code, let body):
            return "Cloud AI error (\(code)): \(body)"
        case .dailyCap:
            return "Soft daily cloud cap reached. Self-rate still works."
        }
    }
}

final class PathReachability: @unchecked Sendable {
    static let shared = PathReachability()

    private let monitor = NWPathMonitor()
    private let lock = NSLock()
    private var _isReachable = true

    var isReachable: Bool {
        lock.lock()
        defer { lock.unlock() }
        return _isReachable
    }

    private init() {
        monitor.pathUpdateHandler = { [weak self] path in
            guard let self else { return }
            self.lock.lock()
            self._isReachable = path.status == .satisfied
            self.lock.unlock()
        }
        monitor.start(queue: DispatchQueue(label: "design.ewew.Dew.path"))
    }
}

struct TagalogCloudAIClient {
    var model = "gpt-4o-mini"
    var endpoint = URL(string: "https://api.openai.com/v1/chat/completions")!

    func requestCorrection(
        prompt: TagalogSeedPrompt,
        transcript: String,
        rating: Int,
        allowCloudAI: Bool,
        softDailyCap: Int,
        cloudCallsToday: Int
    ) async throws -> String {
        guard allowCloudAI else { throw TagalogCloudAIError.killSwitch }
        guard cloudCallsToday < softDailyCap else { throw TagalogCloudAIError.dailyCap }
        guard let apiKey = DewAPIKeyStore.load(), !apiKey.isEmpty else {
            throw TagalogCloudAIError.missingAPIKey
        }
        guard PathReachability.shared.isReachable else { throw TagalogCloudAIError.offline }

        let system = """
        You help Ethan practice Tagalog speaking. Reply in at most 2 short sentences.
        Give a brief correction or a natural follow-up in Tagalog, plus a tiny English gloss if useful.
        No coach persona, no lectures, no emojis, no bullet lists.
        """
        let user = """
        Prompt (Filipino): \(prompt.filipino)
        Gloss: \(prompt.english)
        Ethan said: \(transcript.isEmpty ? "(no transcript)" : transcript)
        Self-rating: \(rating)/3 (1=rough, 2=ok, 3=clear)
        """

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 30

        let body: [String: Any] = [
            "model": model,
            "temperature": 0.4,
            "max_tokens": 120,
            "messages": [
                ["role": "system", "content": system],
                ["role": "user", "content": user]
            ]
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else { throw TagalogCloudAIError.badResponse }
            guard (200..<300).contains(http.statusCode) else {
                let text = String(data: data, encoding: .utf8) ?? ""
                throw TagalogCloudAIError.http(http.statusCode, String(text.prefix(180)))
            }

            guard
                let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                let choices = json["choices"] as? [[String: Any]],
                let message = choices.first?["message"] as? [String: Any],
                let content = message["content"] as? String
            else {
                throw TagalogCloudAIError.badResponse
            }

            return content.trimmingCharacters(in: .whitespacesAndNewlines)
        } catch let error as TagalogCloudAIError {
            throw error
        } catch {
            throw TagalogCloudAIError.offline
        }
    }
}
