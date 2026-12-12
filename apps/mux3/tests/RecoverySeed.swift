import Foundation
import MatrixCore

// create an older message from a separate device on the disposable simulator server.
@main
struct RecoverySeed {
    struct Login: Decodable {
        let server: String
        let user: String
        let password: String
    }

    static func main() async {
        var step = "test login input"
        do {
            let input = FileHandle.standardInput.readDataToEndOfFile()
            let login = try JSONDecoder().decode(Login.self, from: input)
            guard let port = URL(string: login.server)?.port, login.user == "test1",
                  login.server == "http://127.0.0.1:\(port)" else { exit(2) }
            let store = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            defer { try? FileManager.default.removeItem(at: store) }
            step = "sign in"
            let account = try await MatrixAccount.signIn(homeserver: login.server, user: login.user,
                password: login.password, deviceName: "Recovery test", storeDirectory: store, searchIndexKey: nil)
            let key: String
            do {
                step = "first sync"
                _ = try await account.rooms(timeout: 60)
                let status = await account.recoveryStatus()
                step = "initial state " + status.rawValue
                guard status == .disabled || status == .unknown else { throw CancellationError() }
                step = "new backup from " + status.rawValue
                key = try await account.enableRecovery()
                step = "encrypted chat"
                let id = try await account.createRoom(name: "Earlier plans", encrypted: true)
                _ = try await account.messages(roomId: id, limit: 20)
                step = "encrypted send"
                try await account.sendAndWait(roomId: id, text: "Tickets are under the blue hat")
                step = "upload"
                try await account.waitForBackup()
            } catch {
                try? await account.signOut()
                throw error
            }
            step = "sign out"
            try await account.signOut()
            FileHandle.standardOutput.write(try JSONEncoder().encode(["key": key]))
        } catch {
            FileHandle.standardError.write(Data("recovery setup failed during \(step)\n".utf8))
            exit(1)
        }
    }
}
