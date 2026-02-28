import Foundation
import Combine
import Security

class UsageFetcher: ObservableObject {
    @Published var usage: UsageData?
    @Published var error: String?
    @Published var isLoading: Bool = false

    private var lastFetchTime: Date?
    private let minFetchInterval: TimeInterval = 60

    func fetchIfNeeded() {
        if let lastFetch = lastFetchTime, Date().timeIntervalSince(lastFetch) < minFetchInterval {
            return
        }
        fetch()
    }

    func fetch() {
        guard !isLoading else { return }
        isLoading = true
        error = nil

        guard let token = readOAuthToken() else {
            error = "OAuth token not found in Keychain"
            isLoading = false
            return
        }

        guard let url = URL(string: "https://api.anthropic.com/api/oauth/usage") else {
            error = "Invalid URL"
            isLoading = false
            return
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("oauth-2025-04-20", forHTTPHeaderField: "anthropic-beta")
        request.setValue("claude-code/2.0.32", forHTTPHeaderField: "User-Agent")

        URLSession.shared.dataTask(with: request) { [weak self] data, response, err in
            DispatchQueue.main.async {
                self?.isLoading = false
                self?.lastFetchTime = Date()

                if let err = err {
                    self?.error = err.localizedDescription
                    return
                }

                guard let data = data else {
                    self?.error = "No data received"
                    return
                }

                if let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode != 200 {
                    self?.error = "HTTP \(httpResponse.statusCode)"
                    return
                }

                do {
                    self?.usage = try JSONDecoder().decode(UsageData.self, from: data)
                    self?.error = nil
                } catch {
                    self?.error = "Parse error: \(error.localizedDescription)"
                }
            }
        }.resume()
    }

    private func readOAuthToken() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "Claude Code-credentials",
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)

        guard status == errSecSuccess, let data = result as? Data else {
            return nil
        }

        // Parse JSON to extract claudeAiOauth.accessToken
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let oauth = json["claudeAiOauth"] as? [String: Any],
              let accessToken = oauth["accessToken"] as? String else {
            return nil
        }

        return accessToken
    }
}
