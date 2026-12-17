import { readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';

// contract migrate leaves copies of existing records in the old constructor syntax.
// keep nested constructors (such as attachment) and their named arguments intact.
export function updateRecords(source: string) {
  const copies = /\b(?:Composer|Message|Room)\((\w+), (?=\w+=)/g;
  let result = '', pos = 0;
  for (const match of source.matchAll(copies)) {
    const start = match.index! + match[0].length;
    let depth = 0, end = start, quote = '';
    result += source.slice(pos, match.index) + match[1] + ' with { ';
    for (; end < source.length; end++) {
      const char = source[end];
      if (quote) {
        result += char;
        if (char === '\\') result += source[++end];
        else if (char === quote) quote = '';
        continue;
      }
      if (char === '"' || char === '`') quote = char;
      if (char === ')' && !depth) break;
      if ('([{'.includes(char)) depth++;
      if (')]}'.includes(char)) depth--;
      const assign = !depth && char === '=' && /\w/.test(source[end - 1]) && !['=', '>'].includes(source[end + 1]);
      result += assign ? ': ' : char;
    }
    if (end === source.length) throw new Error('unterminated record update');
    result += ' }';
    pos = end + 1;
  }
  return result + source.slice(pos);
}

export function adaptContracts(dir: string) {
  for (const file of ['app', 'sample-members', 'settings']) {
    const path = join(dir, file + '.contract');
    let code = readFileSync(path, 'utf8');
    if (file === 'settings') {
      // the development host has no observe feedback channel. never acknowledge an unsent rating.
      code = code.replace(/  state rated = false[^]*?(?=  derive side =)/, '')
        .replace(/        section testId="feedback-section":[^]*?(?=        \/\/ older encrypted messages)/, '');
    } else {
      code = updateRecords(code).replaceAll('key=composeKey', 'keydown=composeKey');
    }
    writeFileSync(path, code);
  }
}

// writes in one action publish together. capture derived values before the
// writes that invalidate them, including reads inside nested actions.
export function adaptActions(dir: string) {
  function patch(name: string, changes: [string | RegExp, string][]) {
    const path = join(dir, name + '.contract');
    let source = readFileSync(path, 'utf8');
    for (const [search, replacement] of changes) {
      const next = source.replace(search, replacement);
      if (next === source) throw new Error('expected ' + search + ' in ' + name);
      source = next;
    }
    writeFileSync(path, source);
  }
  patch('send-members', [
    ['      if launching:\n', '      let priorMessage = flightMessage\n      let wasLanding = landing\n      let wasExpanding = expandingReply\n      if launching:\n'],
    ['let target = match flightMessage', 'let target = match priorMessage'],
    ['priorTicks < 3 && !landing', 'priorTicks < 3 && !wasLanding'],
    ['if expandingReply && !launching', 'if wasExpanding && !launching'],
  ]);
  patch('receive-members', [
    [/    tailVisit = liveVisit\n    tailAnchor = liveAnchor\n([^]*?      dotsConsumed = true)/, '$1\n    tailVisit = liveVisit\n    tailAnchor = liveAnchor'],
  ]);
  patch('app', [
    [/    nav = back\(nav\)\n(    composerFocus = false[^]*?    if !sheet:)\n      editing = ""\n(      if replying[^]*?        cancelReply\(\))/, '$1\n$2\n      editing = ""\n    nav = back(nav)'],
    [/  action cancelReply:\n    replyVisit = ""\n([^]*?      unsaved = openRoom)/, '  action cancelReply:\n$1\n    replyVisit = ""'],
    ['  action cancelReply:\n', '  action cancelReply:\n    finishReply(holdingSentDraft)\n  action finishReply(heldDraft: bool):\n'],
    ['text: (holdingSentDraft ?', 'text: (heldDraft ?'],
    [/(  action (?:chooseFilter|toInbox|toArchive|chooseList)\b[^\n]*\n)([^]*?)    toTop\(\)\n/g, '$1    toTop()\n$2'],
  ]);
  patch('labels-members', [[/(  action selectLabel\(id: string\):\n)([^]*?)    toTop\(\)\n/, '$1    toTop()\n$2']]);
  patch('voice-members', [
    ['          beginSendFlight(sendId, true)', '          let heldDraft = holdingSentDraft\n          beginSendFlight(sendId, true)'],
    ['            cancelReply()', '            finishReply(heldDraft)'],
  ]);
  patch('app', [
    ['press=focusExample retainFocus', 'role="button" aria-label="Focus reply" press=focusExample retainFocus'],
    ['press=pressField', 'role="button" aria-label="Focus message" press=pressField'],
    ['id="pick-photos"', 'id="pick-photos" aria-label="Choose photos or videos"'],
    ['id="pick-files"', 'id="pick-files" aria-label="Choose files"'],
  ]);
  patch('chat', [['press=info\n                  -exact-press-opacity', 'role="button" press=info\n                  -exact-press-opacity']]);
  patch('voice', [['box id=identifier\n        testId=identifier', 'box role="button" id=identifier\n        testId=identifier']]);
  patch('info', [['id="info-pick-picture"', 'id="info-pick-picture" aria-label="Choose chat picture"']]);
  patch('spaces', [['id="space-pick-picture"', 'id="space-pick-picture" aria-label="Choose space picture"']]);
  patch('search', [
    [/      (text "Couldn’t find that message.*)\n        (color=.*)\n        (text-align=.*)\n        padding="8px 14px"\n        border-radius=18\n        backgroundMaterial="glass"\n        role="status"/,
      '      column padding="8px 14px" border-radius=18 backgroundMaterial="glass" role="status":\n        $1\n          $2\n          $3'],
  ]);
}
