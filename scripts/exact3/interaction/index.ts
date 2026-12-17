import { copyFileSync, readFileSync, readdirSync, rmdirSync, unlinkSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';

// only the temporary ios tree passes through here. the release still uses the
// original toolbar, observation service and desktop drag target.
export function adaptInteraction(dir: string) {
  const read = (name: string) => readFileSync(join(dir, name), 'utf8');
  const write = (name: string, data: string) => writeFileSync(join(dir, name), data);
  const purpose = JSON.parse(read('strings/en.json'));
  const manifest = JSON.parse(read('app.json'));
  const permissions: Record<string, string> = {
    camera: 'NSCameraUsageDescription', microphone: 'NSMicrophoneUsageDescription',
    recognition: 'NSSpeechRecognitionUsageDescription', contacts: 'NSContactsUsageDescription',
  };
  for (const [name, value] of Object.entries(purpose)) {
    // notification authorization uses the system prompt on ios.
    if (name === 'purpose.notifications') continue;
    const key = name.startsWith('purpose.') && permissions[name.slice(8)];
    if (!key) throw Error('unmapped localized string ' + name);
    manifest.apple.permissions[key] = value;
  }
  write('app.json', JSON.stringify(manifest, null, 2) + '\n');
  unlinkSync(join(dir, 'strings/en.json'));
  rmdirSync(join(dir, 'strings'));

  // the isolated build has no analytics destination. retain the latest generic
  // operation name for the local driver without exporting data.
  for (const file of readdirSync(dir).filter(f => f.endsWith('.contract'))) {
    const source = read(file);
    const result = source.replace(/^( +)observe(?:Error)?\(("[\w. -]+")(?:, "MuxOperationError")?\)$/gm,
      '$1lastDiagnostic = $2')
      .replace(/(backgroundMaterial="glass"\s+)-exact-tint-color=/g, '$1-exact-glass-tint=')
      .replace(/(assets\/networks\/\$\{[\w.]+\})\.svg/g, '$1.png');
    if (source !== result) write(file, result);
  }
  const swift = join(dir, 'modules/matrix/ios');
  copyFileSync(join(import.meta.dir, 'Interaction.swift'), join(swift, 'Interaction.swift'));
  copyFileSync(join(import.meta.dir, '../../../apps/mux3/modules/apple/ComposerPaste.swift'), join(swift, 'ComposerPaste.swift'));
  const patch = (file: string, edits: [string | RegExp, string][]) => {
    let source = read(file);
    for (const [pattern, change] of edits) {
      const next = source.replace(pattern, change);
      if (next === source) throw Error('missing ' + pattern + ' in ' + file);
      source = next;
    }
    write(file, source);
  };
  // keep the composer's sibling index stable when the flying bubble lands.
  // otherwise the ios host detaches the active field and dismisses the keyboard.
  const flight = read('app.contract').match(/^            if flying:\n              for m in flightRows key=m\.presentationId:\n[^]*?(?=^            \/\/ the reply bar)/m)?.[0];
  if (!flight) throw Error('missing send flight in app.contract');
  patch('app.contract', [
    [flight, '            view position="absolute" inset=0 z-index=2 pointer-events="none" aria-hidden=true:\n' +
      flight.replace(/^ +/gm, '  $&')],
    // epochAtZero is the origin of the host's monotonic clock. sample it at
    // launch so the first minute of timestamps does not use the boot date.
    ['  task tick mount:', '  task initialTime mount:\n    after(1, step)\n  task tick mount:'],
    ['use overscroll-lights, conversation-anchor', 'use overscroll-lights, conversation-anchor, bounds-reader'],
    [/(action (?:measuredInboxHeader|replyBarResized)\()width: number, /g, '$1'],
    ['  state inboxHeaderHeight = 0', '  state lastDiagnostic = ""\n  state inboxHeaderHeight = 0'],
    ['scrollIntoView("reply-list", lastReplyKey, offset=1000000, behavior="smooth")',
      'scrollIntoView("reply-list", lastReplyKey, block="end", behavior="smooth")'],
    ['scrollIntoView("transcript", lastKey, offset=1000000, behavior="smooth")',
      'scrollIntoView("transcript", lastKey, block="end", behavior="smooth")'],
    // keep send-handoff opacity off the swipeable box so the gesture bridge does not spring-fade it.
    [/^( +)(box id=`bubble-\$\{m\.id\}`\n(?:\1  .*\n)+?)\1  opacity=\(held == m\.id \|\| \(flying && flightId == m\.presentationId\) \? 0 : 1\)\n((?:\1  .*\n)+?)(?= +if m\.isEdited:)/m,
      (_, indent, before, after) => indent + 'view max-width="100%" opacity=(held == m.id || (flying && flightId == m.presentationId) ? 0 : 1):\n' +
        (indent + before + after).replace(/^(?=.)/gm, '  ')],
    [/^( +)(box position="relative"\n(?:\1  .*\n)+?)\1  opacity=\(held == m\.id \|\| \(flying && flightId == m\.presentationId\) \? 0 : 1\)\n((?:\1  .*\n)+?)(?=\1\/\/ its transcript under it)/m,
      (_, indent, before, after) => indent + 'view max-width="100%" opacity=(held == m.id || (flying && flightId == m.presentationId) ? 0 : 1):\n' +
        (indent + before + after).replace(/^(?=.)/gm, '  ')],
    ['after(300, revealNow, wait=idle, max=1000)', 'after(300, revealNow)'],
    [/interactive-widget=\(top\(nav\).*\)/, 'interactive-widget="resizes-content"'],
    ['column flex-shrink=0 role="toolbar" toolbarPlacement="keyboard":', 'column flex-shrink=0:'],
    ['              role="toolbar"\n              toolbarPlacement="keyboard"\n', ''],
    ['margin-bottom=(composerSurface.desktop || compactHeight ? 0 : -16)', 'margin-bottom=(composerFocus || compactHeight ? 0 : -16)'],
    // the host already resizes the viewport when the keyboard appears. leave
    // room for the floating bar, including its 16 point overlap when idle.
    ['(replyOrigin.available ? replyOrigin.bottom : viewport.height * 0.6)', 'viewport.height'],
    ['margin-bottom=(composerSurface.desktop ? 0 : -100)', 'margin-bottom=(composerFocus || compactHeight ? -60 : -44)'],
    ['padding-bottom=(composerSurface.desktop ? 8 : 100)', 'padding-bottom=(composerFocus || compactHeight ? 60 : 44)\n                    scroll-padding-bottom=(composerFocus || compactHeight ? 60 : 44)'],
    ['padding-top=(sampleUnderGlass ? 162 : 8)', 'padding-top=(sampleUnderGlass ? 100 : 8)'],
    // use the text view's actual line metrics. forcing 1.25 can clip the
    // third line even when the native value contains the entire draft.
    [/(testId="(?:sample-)?composer"\n(?: +[^\n]+\n){5} +)line-height=1\.25/g, '$1min-height=48 box-sizing="border-box"'],
    // avoid compositing two overlapping glass layers inside the same field.
    [/backgroundMaterial="glass"\n                        -exact-glass-tint=(appearance\.\w+)/g, 'background-color=$1'],
    ['            drop=desktopDrop\n', ''],
    [/  action desktopDrop\([^]*?  action importFiles\(/, `  action composerPaste(paths: string[]):
    if composerReady && recording == "idle" && editing == "":
      if paths.length > 0:
        importFiles(paths)
      else:
        dropRoom = openRoom
        dropProblem = "Could not paste this attachment."
  action importFiles(`],
    [/^ +paste=composerPaste\n/gm, ''],
    ['conversation-anchor room="active"', 'conversation-anchor room=openRoom editing=editing enabled=(composerReady && recording == "idle" && editing == "") pasted=composerPaste'],
    [/^ +setSelectionRange\("composer", 1000000, 1000000\)\n/m, ''],
    ['z-index=2 resize=measuredInboxHeader:', 'z-index=2:\n                      bounds-reader measured=measuredInboxHeader position="absolute" inset=0 pointer-events="none" aria-hidden=true'],
    ['              resize=replyBarResized\n', ''],
    ['              if dropProblem != "" && dropRoom == openRoom:', '              bounds-reader measured=replyBarResized position="absolute" inset=0 pointer-events="none" aria-hidden=true\n              if dropProblem != "" && dropRoom == openRoom:'],
    ['                        intersect=sawMessage(m.id)\n', ''],
    ['                        if m.id == "~older":', `                        if newLineAt >= 0 && !m.isOwn && !seenUnread.includes(m.id):
                          bounds-reader item=m.id exposed=sawMessage position="absolute" inset=0 pointer-events="none" aria-hidden=true
                        if m.id == "~older":`],
  ]);
  patch('sample-members.contract', [['sampleInbox(sampling) with time.epochAtZero', 'sampleInbox(sampling) with shown']]);
  for (const file of ['app.contract', 'voice-members.contract']) {
    patch(file, [['sendId, session.userId, shown)', 'sendId, session.userId, time.epochAtZero + performanceNow())']]);
  }
  patch('details-members.contract', [
    ['action sawMessage(id: string, e: IntersectionObserverEntry):\n    if e.isIntersecting && ', 'action sawMessage(id: string):\n    if '],
    ['scrollIntoView("transcript", lastKey, offset=1000000, behavior="smooth")',
      'scrollIntoView("transcript", lastKey, block="end", behavior="smooth")'],
  ]);
  patch('send-members.contract', [
    ['scrollIntoView("transcript", id, offset=1000000, behavior="smooth")',
      'scrollIntoView("transcript", id, block="end", behavior="smooth")'],
    ['        let end = fieldBottom - field.height - 6 - (composerSurface.desktop ? 8 : 0) - below - remaining\n        let displayed = replying ? fieldBottom + row.y + row.height - field.y - field.height : row.y + row.height',
      '        let settledField = composer.text == "" && composer.attachments.length == 0 && !viewport.accessibilityTextSize && !composerSurface.desktop ? min(field.height, 48) : field.height\n        let end = fieldBottom - settledField - 6 - (composerSurface.desktop ? 8 : 0) - below - remaining\n        let listFrame = frame("transcript")\n        let pageBounds = frame("conversation")\n        let scrollShift = !listFrame.unavailable && !pageBounds.unavailable ? max(0, pageBounds.y - listFrame.y) : 0\n        let displayed = replying ? fieldBottom + row.y + row.height - field.y - field.height : row.y + row.height + scrollShift'],
  ]);
  // the apple host resolves named theme symbols at compile time.
  const mark = read('details.contract').match(/    image \(level == 3 .*\n((?:      .*\n)+)/);
  if (!mark) throw Error('missing receipt image');
  const image = (symbol: string) => '      image "symbol:' + symbol + '"\n' + mark[1].replace(/^      /gm, '        ');
  patch('details.contract', [
    [mark[0], '    if level == 3:\n' + image('icon.seen') + '    elif bare:\n' + image('checkmark') + '    else:\n' + image('icon.sent')],
    // intrinsic content can grow with dynamic type. reserve the baseline height
    // while the label is in flight and keep the original read-only gap.
    ['  state measuredHeight = 15\n', ''],
    [/  action measure\(width: number, height: number\):\n    if height > 0:\n      measuredHeight = height\n/, ''],
    ['height=(caption != "" ? measuredHeight + readGap : 0)', `min-height=(caption != "" ? 15 + readGap : 0)
      padding-bottom=(caption != "" ? (readGap == 4 ? 4 : (readGap == 1 ? 1 : 0)) : 0)
      box-sizing="border-box"`],
    ['      transition=spacing\n', '      -exact-layout-transition=(spacing == "none" ? "none" : "315ms cubic-bezier(.32,.32,.21,1)")\n'],
    ['        resize=measure\n', ''],
  ]);
}
