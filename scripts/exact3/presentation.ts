import { cpSync, readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';

const resources = join(import.meta.dir, 'presentation');

// use the same actions and message data as the shipping app. the ios host
// presents dialogs outside the navigation bar and takes sheet heights from routes.
export function adaptPresentation(dir: string) {
  function patch(name: string, edits: [string | RegExp, string][]) {
    const file = join(dir, name + '.contract');
    let source = readFileSync(file, 'utf8');
    for (const [before, after] of edits) {
      const next = source.replace(before, after);
      if (next === source) throw Error('expected ' + before + ' in ' + name);
      source = next;
    }
    writeFileSync(file, source);
  }

  patch('app', [
    [/^( +(?:signIn|loginHelp) "[^"]+")$/gm, '$1 modal detents="large"'],
    [/^( +(?:inboxes|gifs|reactions) "[^"]+")$/gm, '$1 modal detents="medium,large"'],
    [/^( +(?:customName|addMember) "[^"]+")$/gm, '$1 modal'],
    [' navigationDetent="large"', ''],
    [/^ +navigationDetent="medium large"\n/m, ''],
    // let uikit perform a standard push or full screen presentation. the
    // ios host does not support a custom zoom source on a route.
    [/^ +navigationSource=.*\n/gm, ''],
  ]);
  // the module presenter requires a free root controller. keep the picture
  // editors and their info parent on the stack. the other editors stay modal.
  patch('info', [
    ['      navigationPresentation="fullscreen"\n      navigationSource="chat-title"\n', ''],
    ['      navigationPresentation="modal"\n      navigationScroll="info-sheet"', '      navigationScroll="info-sheet"'],
    [/^ +navigationSource=.*\n/gm, ''],
  ]);
  patch('login-help', [[' navigationDetent="large"', '']]);
  for (const file of ['gif', 'emoji']) patch(file, [[/^ +navigationDetent="medium large"\n/m, '']]);

  // the two native controls emit local yyyy-mm-dd and hh:mm. preserve the
  // original single local wall time value, including when time is edited first.
  patch('send-later-members', [
    ['  action pickLater(v: string):\n    laterWhen = v\n', readFileSync(join(resources, 'schedule.contract'), 'utf8')],
  ]);
  patch('app', [[/^( +)pick=pickLater,/gm, '$1pickDay=pickLaterDay,\n$1pick=pickLater,']]);
  patch('send-later', [
    ['    pick: action', '    pickDay: action\n    pick: action'],
    [/            input type="datetime-local"[^]*?              min-width=0/, [
      '            input type="date" value=picked.slice(0, 10) input=pickDay disabled=saving',
      '              aria-label=`${verb} date` testId="later-date" min-width=0',
      '            input type="time" value=picked.slice(11) input=pick disabled=saving',
      '              aria-label=`${verb} time` testId="later-when" min-width=0',
    ].join('\n')],
  ]);

  // keep the visible add-panel buttons, including their icons. the built-in
  // file input always opens documents, even when its accept list is images.
  const manifest = join(dir, 'app.json');
  const config = JSON.parse(readFileSync(manifest, 'utf8'));
  config.packages = [...new Set([...config.packages, 'local/picker'])];
  writeFileSync(manifest, JSON.stringify(config, null, 2) + '\n');
  cpSync(join(resources, 'picker'), join(dir, 'modules/picker'), { recursive: true });
  const picker = readFileSync(join(resources, 'picker.contract'), 'utf8');
  patch('attach', [
    [/^/, 'use SelectedFile from "local/picker"\n'],
    ['chosenOf(f: Picked)', 'chosenOf(f: SelectedFile)'],
    [/  width=\(match f.width .*height=\(match f.height .*\)/, '  width=f.width, height=f.height)'],
  ]);
  patch('app', [
    [/^/, 'use PickerSelection, SelectedFile, chooseAttachments from "local/picker"\n'],
    [/\bPicked\[\]/g, 'SelectedFile[]'],
    ['  action choosePhotos:', picker + '  action choosePhotos:'],
    ['showPicker("pick-photos")', 'openPicker("photos")'],
    ['showPicker("pick-files")', 'openPicker("files")'],
    [/^                \/\/ no HEIC[^]*?                  testId="pick-files"\n/m, ''],
    [/^ +pick=(?:pickSpacePicture|picturePicked),\n/gm, ''],
    ['      dialog id="later-refused"', [
      '      dialog id="pick-failed" role="alertdialog" aria-label="Couldn’t Add Attachment":',
      '        text "Choose the file again or try another one."',
      '        button commandfor="pick-failed" command="close":',
      '          text "OK"',
      '      dialog id="later-refused"',
    ].join('\n')],
  ]);
  for (const [file, kind] of [['info', 'group'], ['spaces', 'space']]) {
    patch(file + '-members', [
      [/^/, 'use SelectedFile from "local/picker"\n'],
      [/\bPicked\[\]/g, 'SelectedFile[]'],
      [/showPicker\("(?:info|space)-pick-picture"\)/, 'openPicker("' + kind + '")'],
    ]);
    patch(file, [
      ['    pick: action\n', ''],
      [/^ +input type="file"\n[^]*? +testId="(?:info|space)-pick-picture"\n/m, ''],
    ]);
  }

  patch('menu', [['role="menu"', 'role="group" aria-label="Message actions"']]);
  patch('send-later-members', [['  action holdSend:\n    haptic("impact-light")',
    '  action holdSend:\n    if canLater && composerReady:\n      haptic("impact-light")\n      showModal("send-later-menu")']]);
  patch('app', [
    ['  action aim(id: string):\n    aimed = id',
      '  action aim(id: string):\n    if !selecting:\n      aimed = id\n      showModal("chat-menu")'],
    [/^ +menu="(?:chat-menu|sample-pin-menu)",\n/gm, ''],
  ]);
  patch('sample-members', [['    sampleTarget = id', '    sampleTarget = id\n    showModal("sample-pin-menu")']]);
  patch('bookmarks-members', [['    aimedBookmark = event', '    aimedBookmark = event\n    showModal("bookmark-menu")']]);
  patch('inbox', [
    ['    menu: string\n', ''],
    ['button role="menuitemradio"', 'button role="checkbox"'],
    ['          text filterName(f)', '          if filter == f:\n            image "symbol:checkmark"\n          text filterName(f)'],
  ]);
  patch('sheet', [
    ['    largeText: bool\n  view:\n    for l in labels',
      '    largeText: bool\n  action openLabelMenu(id: string):\n    showModal(`label-menu-${id}`)\n  view:\n    for l in labels'],
    ['view contextPopover=`label-menu-${l.id}`:', 'view gesture="long-press(duration=0.4)" longpress=openLabelMenu(l.id):'],
  ]);
  for (const name of ['app', 'bookmarks', 'chat', 'inbox', 'info', 'send-later', 'sheet', 'details']) {
    const file = join(dir, name + '.contract');
    const source = readFileSync(file, 'utf8');
    writeFileSync(file, toSheets(source));
  }
}

function toSheets(source: string) {
  source = source
    .replace(/\s+contextPopover=(?:"[^"]+"|\([^\n]+\))/g, '')
    .replace(/contextmenu=(?=hold(?:Media)?\b)/g, 'gesture="swipe(right); long-press(duration=0.4)" longpress=')
    .replaceAll('contextmenu=', 'gesture="long-press(duration=0.4)" longpress=')
    .replaceAll('contextPreview=true', 'appearance="none"')
    .replace(/popovertarget=(\S+)\s+popovertargetaction="hide"/g, 'commandfor=$1 command="close"')
    .replace(/popovertarget=("[^"]+"|`[^`]+`)/g, 'commandfor=$1 command="show-modal"');

  const lines = source.split('\n');
  const out: string[] = [];
  for (let i = 0; i < lines.length; i++) {
    const root = lines[i].match(/^( +)column id=(\S+)(.*?) popover="auto" role="menu"(.*):$/);
    if (!root) {
      out.push(lines[i]);
      continue;
    }
    const [, indent, id, props, rest] = root;
    out.push(indent + 'dialog id=' + id + props + rest + ' navigationDetent="fit-content large":');
    out.push(indent + '  scroll display="flex" flex-direction="column" max-height="80vh" padding="20px 16px" gap=4:');
    while (i + 1 < lines.length && lines[i + 1].startsWith(indent + '  ')) {
      const line = lines[++i];
      out.push('  ' + line.replace(/^( +)button (?!appearance=)/,
        '$1button min-height=44 display="flex" align-items="center" gap=12 padding="8px 12px" text-align="start" '));
    }
    out.push(indent + '    button commandfor=' + id + ' command="close" min-height=44:');
    out.push(indent + '      text "Cancel"');
  }
  return out.join('\n');
}
