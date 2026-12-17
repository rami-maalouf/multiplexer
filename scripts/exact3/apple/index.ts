import { copyFileSync, mkdirSync, readFileSync, readdirSync, unlinkSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';

// only change the staged tree. all three existing native views and the data provider
// share one module instance per session, including its subscriptions and media cache.
export function adaptApple(dir: string) {
  const old = join(dir, 'modules/apple');
  const pkg = join(dir, 'modules/matrix');
  const ios = join(pkg, 'ios');
  mkdirSync(ios, { recursive: true });
  copyFileSync(join(import.meta.dir, 'module.contract'), join(pkg, 'module.contract'));
  copyFileSync(join(import.meta.dir, 'MatrixBridge.swift'), join(ios, 'MatrixBridge.swift'));
  copyFileSync(join(import.meta.dir, 'AttachmentFiles.swift'), join(ios, 'AttachmentFiles.swift'));
  const config = JSON.parse(readFileSync(join(dir, 'app.json'), 'utf8'));
  // a successful future host check must never make this probe a shipping update.
  config.id = config.app.id = 'com.ramimaalouf.multiplexer.exact3.contract';
  config.launch = config.launch.filter((name: string) => name !== 'observe');
  delete config.moduleConfig.observe;
  delete config.deploy;
  delete config.env;
  config.modules = (config.modules ?? []).filter((name: string) => !['accent-picker', 'overscroll-lights', 'zoom-photo'].includes(name));
  config.packages = [...new Set([...(config.packages ?? []), 'local/matrix'])];
  writeFileSync(join(dir, 'app.json'), JSON.stringify(config, null, 2) + '\n');

  function edit(file: string, change: (source: string) => string) {
    const path = join(dir, file);
    const source = readFileSync(path, 'utf8');
    const result = change(source);
    if (result === source) throw Error(`could not adapt ${file}`);
    writeFileSync(path, result);
  }
  edit('app.contract', source => 'use overscroll-lights, conversation-anchor from "local/matrix"\n' +
    source.replace('bottom-padding="98"', 'bottomPadding="98"')
      .replace(/(column id="conversation"[\s\S]*?view height=0 flex-shrink=0 aria-hidden=true)/,
        '$1\n            conversation-anchor room="active" position="absolute" width=1 height=1 pointer-events="none" aria-hidden=true'));
  edit('details.contract', source => 'use zoom-photo from "local/matrix"\n' +
    source.replace('preview-path=', 'previewPath=').replace('original-path=', 'originalPath=')
      .replace('description-text=', 'descriptionText='));
  edit('settings.contract', source => 'use accent-picker from "local/matrix"\n' + source);

  for (const file of readdirSync(old).filter(file => file.endsWith('.swift'))) {
    const from = join(old, file);
    let source = readFileSync(from, 'utf8');
    if (file === 'Matrix.swift') {
      source = source.replace('let exactModule: ExactModule.Type = Matrix.self', '')
        .replace('ExactNativeFactory { _,', 'ExactNativeFactory(for: Matrix.self) { _,')
        .replace('return views', `views["conversation-anchor"] = ExactNativeFactory(for: Matrix.self, firstFrame: true) { module, props, events in
            try ConversationAnchor(module, props, events)
        }
        views["bounds-reader"] = ExactNativeFactory(for: Matrix.self, firstFrame: true) { _, props, events in
            try BoundsReader(props, events)
        }
        return views`)
        .replace('override class var views:', `weak var composerAnchor: UIView?
    let delivery = DeliveryState()
    var revisions: [String: Double] = [:]
    var subscriptions: [UInt64: AsyncStream<MatrixRevisions>.Continuation] = [:]

    override func destroy() {
        subscriptions.values.forEach { $0.finish() }
        subscriptions.removeAll()
        lifecycle.forEach(NotificationCenter.default.removeObserver)
        lifecycle.removeAll()
        typing = nil
    }

    override class var views:`)
        .replace('IOSPushConfiguration.sessionService(agent: context.agent)', '"com.ramimaalouf.multiplexer.exact3.contract.session"')
        .replace(/#if os\(macOS\)\s*let group: URL\? = nil[\s\S]*?#endif/, 'let group: URL? = nil')
        .replace('MainActor.assumeIsolated { sendOrigin() }', 'sendOrigin()')
        .replace('private static func snapshot(', 'nonisolated private static func snapshot(')
        .replace(/snapshots\.async \{[\s\S]*?\n                    \}/, `do {
                        let result: String = try await withCheckedThrowingContinuation { done in
                            snapshots.async {
                                done.resume(with: Result { try Self.snapshot(in: directory, room: room, saving: text) })
                            }
                        }
                        reply.send(["text": result])
                    } catch {
                        reply.fail("snapshot unavailable")
                    }`)
        .replaceAll('context.changed', 'notify');
      // the two filenames are internal to the separately linked core. derive them from its source.
      const account = readFileSync(join(import.meta.dir, '../../../matrix-core/Sources/MatrixCore/MatrixAccount.swift'), 'utf8');
      const names = account.match(/^func mediaKey\([\s\S]+?^func avatarFileName\(.*$/m)?.[0];
      if (!names) throw Error('could not locate matrix media names');
      source += '\n' + names + '\n';
      if (!source.includes('SessionKeychain(service: "' + config.id + '.session")') ||
          !source.includes('let group: URL? = nil') || source.includes('containerURL(forSecurityApplicationGroupIdentifier:')) {
        throw Error('could not isolate the diagnostic session');
      }
    } else if (file === 'SendAnimation.swift') {
      source = source.replace('context.sessionView as? UIView', 'composerAnchor?.window')
        .replace('private let unavailableSendOrigin', '@MainActor private let unavailableSendOrigin');
    } else if (file === 'PhoneContacts.swift') {
      source = source.replace('deinit { observers.', 'isolated deinit { observers.');
    } else if (file === 'Typing.swift') {
      source = source.replace('module?.context.changed', 'module?.notify');
    } else if (file === 'OverscrollLights.swift') {
      source = source.replace('props["bottom-padding"]', 'props["bottomPadding"]')
        .replaceAll('_, _ in self?.update()', '_, _ in MainActor.assumeIsolated { self?.update() }');
    } else if (file === 'PhotoViewer.swift') {
      source = source.replace('props["preview-path"]', 'props["previewPath"]').replace('props["original-path"]', 'props["originalPath"]')
        .replace('props["description-text"]', 'props["descriptionText"]')
        .replace('private static func decode(', 'nonisolated private static func decode(');
    }
    writeFileSync(join(ios, file), 'import ExactAppModules\n@preconcurrency import MatrixCore\n' + source);
    unlinkSync(from);
  }
}
