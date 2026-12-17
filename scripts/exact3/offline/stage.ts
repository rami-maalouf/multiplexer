import { readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { sampleInbox } from '../../../apps/multiplexer/sample';

// keep the session's real updates, pending sends and UI. replace the SDK entry
// points only in the simulator fixture's throwaway copy of the native module.
export function stageOffline(dir: string) {
  const file = join(dir, 'Matrix.swift');
  const source = readFileSync(file, 'utf8');
  const service = 'com.ramimaalouf.multiplexer.exact3.contract.session';
  if (!source.includes(service)) throw Error('expected the staged original simulator module');
  const room = sampleInbox(true, Date.now()).rooms.find(r => r.id === 'maya');
  if (!room) throw Error('missing sample chat');
  const fixture = readFileSync(join(import.meta.dir, 'Offline.swift'), 'utf8')
    .replace('SAMPLE_ROOM', JSON.stringify({ ...room, unread: 0, oneToOne: true,
      lastMessage: 'See you soon!', lastIsOwn: true, lastStatus: 'delivered' }));
  const result = source
    .replace(service, 'org.exact.skeleton.mux-offline.session')
    .replace(/case "session":[^]*?case "keptLinkPreviews":/, `case "session":
            offline.observe(self)
            return ["userId": "me", "store": "offline"]
        case "keptLinkPreviews":`)
    .replace(/    override func later\([^]*?\n    \}\n/, `    private let offline = Offline()
    override func later(_ request: [String: Any], reply: ExactReply) {
        Task { @MainActor in
            do {
                if request["op"] as? String == "send" { try await Task.sleep(for: .milliseconds(300)) }
                reply.send(try offline.answer(request))
            } catch { reply.fail(String(describing: error)) }
        }
    }
`)
    .replace(/(func signedIn\(\) async throws -> MatrixAccount \{)[^]*?\n    \}/, `$1
        throw ExactNativeRefusal("offline")
    }`);
  if (result.includes(service) || !result.includes('throw ExactNativeRefusal("offline")') ||
      !result.includes('offline.answer(request)') || !result.includes('"store": "offline"') ||
      /MatrixAccount\.restore|case "signIn"|defer \{ signOutPending/.test(result)) {
    throw Error('could not isolate offline simulator session');
  }
  writeFileSync(file, result);
  writeFileSync(join(dir, 'Offline.swift'), fixture);
}

if (import.meta.main) stageOffline(Bun.argv[2]);
