import Foundation

struct ServerFeatures: Decodable {
    let unstable_features: [String: Bool]?
    var delayedMessages: Bool { unstable_features?["org.matrix.msc4140"] == true }

    // some servers list delayed events even with delayed delivery switched off.
    // never probe by sending a message. the public versions endpoint needs no token.
    static func supportsScheduling(_ address: String) async -> Bool {
        guard let server = URL(string: address), server.user == nil, server.password == nil, server.host != nil,
              server.scheme == "https" || (server.scheme == "http" && ["localhost", "127.0.0.1"].contains(server.host))
        else { return false }
        var request = URLRequest(url: server.appending(path: "_matrix/client/versions"))
        request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        request.timeoutInterval = 8
        request.httpShouldHandleCookies = false
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let features = try? JSONDecoder().decode(Self.self, from: data) else { return false }
        return features.delayedMessages
    }
}
