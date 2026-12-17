// ibex currently rejects these properties while loading the entire app. derive the
// equivalent unicode ranges once on the build host, keeping the original pattern.
export function expandEmojiProperties(pattern: string) {
  const classes = new Map<string, string>();
  return pattern.replace(/\\p\{(Emoji_Presentation|Extended_Pictographic|Emoji_Modifier|Regional_Indicator)\}/g, property => {
    const known = classes.get(property);
    if (known) return known;
    const match = new RegExp(property, 'u');
    const escape = (point: number) => '\\u{' + point.toString(16) + '}';
    const ranges: string[] = [];
    let start = -1;
    for (let point = 0; point <= 0x110000; point++) {
      if (point < 0x110000 && match.test(String.fromCodePoint(point))) {
        if (start < 0) start = point;
      } else if (start >= 0) {
        ranges.push(escape(start) + (point === start + 1 ? '' : '-' + escape(point - 1)));
        start = -1;
      }
    }
    if (!ranges.length) throw Error('empty unicode property ' + property);
    const result = '[' + ranges.join('') + ']';
    classes.set(property, result);
    return result;
  });
}
