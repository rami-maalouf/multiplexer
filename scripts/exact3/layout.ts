import { cpSync, readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';

// only transform a disposable copy of the migrated contracts. the shipping app
// still uses the original styles and platform implementations.
export function adaptLayout(dir: string) {
  const manifest = join(dir, 'app.json');
  const config = JSON.parse(readFileSync(manifest, 'utf8'));
  config.packages = [...new Set([...(config.packages ?? []), 'local/layout'])];
  writeFileSync(manifest, JSON.stringify(config, null, 2) + '\n');
  cpSync(join(import.meta.dir, 'layout'), join(dir, 'modules/layout'), { recursive: true });

  for (const name of ['app', 'attach', 'bookmarks', 'bubble', 'chat', 'details', 'gif', 'inbox', 'info', 'labels', 'menu', 'reply-focus', 'search', 'send-later', 'settings', 'spaces', 'typing']) {
    const file = join(dir, name + '.contract');
    let text = readFileSync(file, 'utf8');
    text = text.replace(/^( +)hr$/gm, '$1hr border-color="-exact-separator"')
      .replaceAll('width="33.333%"', 'width="33.33%"')
      .replace(' order=-1 ', ' ')
      .replace(/^ +order=\(desktop \? -1 : 0\)\n/m, '')
      .replace(/^ +user-select="none"\n/gm, '')
      .replace(/^ +vertical-align="-0.125em"\n/gm, '')
      .replace('visibility="hidden"', 'opacity=0')
      .replace(/^ +transform-origin=(?:\(.*\)|origin)\n/gm, '')
      .replace(/^ +outline="none"\n/gm, '')
      .replace(/^ +scroll-behavior=.*\n/gm, '')
      .replace('(voiceOffered ? "300ms 70ms cubic-bezier(.32,.72,0,1)" : "300ms cubic-bezier(.32,.72,0,1)")', '"300ms cubic-bezier(.32,.72,0,1)"')
      .replace('flex=(desktop && !largeText ? "1 1 0%" : "1 1 10rem")', 'flex="1 1 10rem"');

    // the grouped list's implicit button tints come from theme lookups that
    // the ios linker cannot evaluate. retain the same enabled and disabled ink.
    if (['labels', 'spaces', 'send-later'].includes(name)) {
      const tint = '(saving ? "-exact-tertiary-label" : "AccentColor")';
      text = text.replace(/(button press=(?:create|choose)\("[^"]*"\) disabled=saving)/g, '$1 color=' + tint)
        .replace('image "symbol:add"', 'image "symbol:add" color=' + tint);
    }
    if (name === 'typing') {
      const pulse = (delay: number) => `"pulseDot 1050ms ${delay}ms ease-in-out infinite both"`;
      text = text.replace('`pulseDot 1050ms ${i * 160}ms ease-in-out infinite both`',
        `(i == 0 ? ${pulse(0)} : (i == 1 ? ${pulse(160)} : ${pulse(320)}))`);
    }
    // repeated children require a container, not a text leaf. retain per-run
    // links and styling, including the original whitespace inside the text.
    if (['bookmarks', 'search', 'details'].includes(name)) {
      text = text.replace(/^( +)text (.*:\n +(?:if|for) )/gm, (_, indent, body) =>
        indent + 'row flex-wrap="wrap" align-items="baseline" ' + body.replace(' overflow-wrap="break-word" hyphens="none"', ''));
    }
    if (name === 'app') {
      // the host requires static clipping. leave room for the 6.65 point
      // tail except when revealing a tall draft, keeping the same baseline.
      const crop = 'flightPhase < 4 && flightHeight > draftHeight';
      // a full-screen presentation swallows keyboard resizing in the nested
      // sample conversation. keep it on the main stack with its own done button.
      text = text.replace(/^( +(?:camera|portrait|photo|video) "[^"]+")(:?)$/gm, '$1 fullscreen$2')
        .replace('navigationPresentation="fullscreen" navigationScroll="sample-rooms"', 'navigationBar="none" navigationScroll="sample-rooms"')
        .replace(/            header display="flex" align-items="center":\n              text \(viewport.accessibilityTextSize \? "Try Mux" : "Sample Inbox"\)[^]*?text "Done"/,
          `            row justify-content="flex-end" align-items="center" height=44 padding="0 16px":
              button press=closeSample testId="leave-sample" buttonStyle="glass" min-width=74 min-height=44:
                text "Done"
            text (viewport.accessibilityTextSize ? "Try Mux" : "Sample Inbox") role="heading"
              aria-level=1
              font="-exact-large-title"
              font-weight=700
              padding="13px 16px 8px"`)
        .replace('image r.avatar width="100%" height="100%"', 'image r.avatar width="100%" height=(desktop ? 34 : 48)')
        .replace(/(image m.image width="100%"\n +)height="100%"(\n +object-fit="cover"\n +opacity=\(m.state)/g, '$1position="absolute" inset=0$2')
        .replace(`overflow=(${crop} ? "hidden" : "visible")`,
          `overflow="hidden" padding-bottom=(${crop} ? 0 : 7) margin-bottom=(${crop} ? 0 : -7)`)
        // custom rows no longer get the native list's inset separator. anchor
        // it to the preview column so it follows the avatar and selection mark.
        .replace('column flex=1 min-width=0 gap=2 padding=(desktop ? "7px 0" : "10px 0"):',
          'column position="relative" flex=1 min-width=0 gap=2 padding=(desktop ? "7px 0" : "9px 0"):\n' +
          '        view position="absolute" left=0 right=0 bottom=0 height=0.5 background-color="-exact-separator" aria-hidden=true')
        .replace('column gap=10 padding="8px 16px 12px" border-bottom="none":',
          'column position="relative" gap=8 padding="8px 16px 12px" border-bottom="none":\n' +
          '                view position="absolute" left=16 right=16 top=0 height=0.5 background-color="-exact-separator" aria-hidden=true');
    }
    if (name === 'chat') {
      // the button's intrinsic size accounts for the chevron alone. include
      // the conditional count, including the capped "999+" and larger font.
      text = text.replace(/(button id="back"\n +press=back\n +buttonStyle="glass"\n +)min-width=44/,
        '$1width=(unread > 0 ? 28 + labelSize * (1.2 + 0.6 * unreadText(unread).length) : 44)');
    }
    if (name === 'settings') {
      text = text.replace(/(image profile.avatar width="100%"\n +)height="100%"/, '$1height=side')
        .replace(/^( +)(input type="checkbox" switch\n(?: +(?:checked|change|disabled|aria-label|testId|margin|flex-shrink)=.*\n)+)/gm,
          (_, indent, input) => indent + 'view flex-shrink=0:\n' + indent + input.replace(/^/gm, '  ').trimEnd() + '\n');
    }
    if (name === 'inbox') {
      text = text.replace('image r.avatar width="100%" height="100%"', 'image r.avatar width="100%" height=size')
        .replace('padding="4px 8px 12px" border-bottom="none" testId="pinned"', 'padding="4px 8px 10px" border-bottom="none" testId="pinned"');
    }
    if (name === 'search') {
      text = text.replace(/(view width="100%"\n +)height="100%"(\n +background-color="-exact-tertiary-fill")/, '$1aspect-ratio="1"$2')
        .replace('image message.picture width="100%" height="100%"', 'image message.picture position="absolute" inset=0');
    }
    if (name === 'info') {
      text = text.replace('image m.image width="100%" height="100%"', 'image m.image position="absolute" inset=0')
        .replace('button press=reset destructive=true disabled=saving', 'button press=reset destructive=true disabled=saving color=(saving ? "-exact-tertiary-label" : "-exact-system-red")')
        // each grid must have a static track count. keep the three-column
        // layout for larger accessibility text without maintaining two views.
        .replace(/^( +)view display="grid"\n\1 +grid-template-columns=\(largeText .+\n(?:\1 +.*\n)+/m,
          (block, indent) => {
            const grid = (count: number) => block.trimEnd().replace(/^/gm, '  ')
              .replace(/grid-template-columns=.*/, `grid-template-columns="repeat(${count}, 1fr)"`);
            return `${indent}if largeText:\n${grid(3)}\n${indent}else:\n${grid(4)}\n`;
          });
    }
    if (name === 'bubble') {
      text = text.replace('image picture width="100%" height="100%"', 'image picture width="100%" height=size')
        .replace('svg position="absolute" bottom=-6.65', 'svg color=fill position="absolute" bottom=-6.65')
        .replace('fill=fill\n', 'fill="currentColor"\n')
        .replace('padding=(card ? "4px 4px 9px" : "8px 14px 9px")', 'padding-top=(card ? 4 : 8) padding-bottom=9 padding-left=(card ? 4 : 14) padding-right=(card ? 4 : 14)')
        .replace(/margin=`-12px .*?`/, 'margin-top=-12 margin-bottom=-12 margin-right=(outgoing ? 19 + indent : 19) margin-left=(outgoing ? 19 : 19 + indent)')
        .replace('fill="-exact-background"', 'fill="light-dark(#ffffff, #000000)"')
        .replace('stroke="-exact-separator"', 'stroke="light-dark(#c6c6c8, #38383a)"')
        .replace('stroke="-exact-fill"', 'stroke="light-dark(#e3e3e5, #39393b)"');
    }
    if (name === 'details') {
      text = text.replaceAll('text r.text color=', 'text r.text white-space="pre-wrap" overflow-wrap="break-word" hyphens="none" min-width=0 color=')
        .replace('view width=`${width}rem` max-width="100%" aspect-ratio=ratio:', 'view position="relative" width=`${width}rem` max-width="100%" aspect-ratio=ratio:')
        .replace('image picture width="100%" height="100%"', 'image picture position="absolute" inset=0')
        .replace('image poster width="100%" height="100%"', 'image poster position="absolute" inset=0')
        .replace(/padding=\(own \? \(direct .*\)/, 'padding-top=(own && direct ? 0 : 3) padding-right=(own ? indent + (direct ? 20 : 6) : 0) padding-left=(own ? 0 : indent + 6)')
        .replace('padding=(linkOnly && preview.image == "" ? "4px 10px 0" : "0 10px")', 'padding-top=(linkOnly && preview.image == "" ? 4 : 0) padding-left=10 padding-right=10');
    }
    if (name === 'attach') {
      text = 'use transfer-ring from "local/layout"\n' + text.replace(
        /^    svg width=size\n(?:      .*\n)+?      role="progressbar"\n(?:      .*\n)+?        stroke-dasharray=.*$/m,
        '    transfer-ring width=size height=size fraction=fraction ink=color track=track aria-label="Uploading"');
    }
    text = edges(text);
    writeFileSync(file, text);
  }
}

// replace the two composited gradient layers with the same native material and tint.
function edges(text: string) {
  if (!/\b(mask|background)-image=/.test(text)) return text;
  return 'use screen-fade from "local/layout"\n' + text
    .replace(/^( +)view position="absolute"\n((?: +(?:left|right|top|bottom|pointer-events|aria-hidden)=.*\n)+)(?: +backgroundMaterial=.+\n)? +background-image="linear-gradient\(to (bottom|top), -exact-background.*\n/gm,
      (_, space, attrs, edge) => space + 'screen-fade kind="' + (edge === 'bottom' ? 'top-solid' : 'bottom-solid') + '" position="absolute"\n' + attrs)
    .replace(/^( +)view position="absolute"\n((?: +(?:left|right|top|bottom|pointer-events|aria-hidden)=.*\n)+) +backgroundMaterial=.+\n +mask-image="linear-gradient\(to (bottom|top), .*\n +view position="absolute"\n(?: +(?:left|right|top|bottom|pointer-events|aria-hidden|background-color)=.*\n)+ +(?:mask|background)-image=.*\n/gm,
      (_, space, attrs, edge) => space + 'screen-fade kind="' + (edge === 'bottom' ? 'top' : 'bottom') + '" position="absolute"\n' + attrs)
    .replace(/^( +)background-image="linear-gradient\(to (top|bottom), rgba.*\n/gm,
      (_, space, edge) => space + 'screen-fade position="absolute" inset=0 kind="' + (edge === 'bottom' ? 'media-top' : 'media-bottom') + '" pointer-events="none"\n')
    .replace(/^( +)mask-image="linear-gradient\(to bottom, transparent, black 14px\)"\n((?:\1.*\n)*?\1children\n)/m,
      '$2$1screen-fade kind="reply" position="absolute" top=0 left=0 right=0 height=14 pointer-events="none"\n');
}
