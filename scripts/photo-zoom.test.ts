import { test } from 'bun:test';
import { mkdtempSync, writeFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';

const simulator = process.env.SIMULATOR;
test.skipIf(!simulator)('photo zoom survives preview replacement and fits both orientations', () => {
  const directory = mkdtempSync(join(tmpdir(), 'mux-photo-'));
  try {
    const fixture = join(directory, 'Fixture.swift');
    writeFileSync(fixture, `
import UIKit
@main struct Check {
    @MainActor static func main() {
        let viewport = PhotoScrollView(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        func photo(_ width: CGFloat, _ height: CGFloat) -> UIImage {
            UIGraphicsImageRenderer(size: CGSize(width: width, height: height)).image { c in
                UIColor.red.setFill()
                c.fill(CGRect(x: 0, y: 0, width: width, height: height))
            }
        }
        viewport.show(photo(200, 150))
        viewport.layoutIfNeeded()
        precondition(viewport.picture.frame == CGRect(x: 0, y: 275.75, width: 390, height: 292.5))
        viewport.toggleZoom(at: CGPoint(x: 230, y: 140), animated: false)
        precondition(viewport.zoomScale > 2 && viewport.contentOffset.x > 0)
        let before = viewport.contentOffset
        let zoom = viewport.zoomScale
        viewport.show(photo(400, 300))
        viewport.layoutIfNeeded()
        precondition(viewport.contentOffset == before && viewport.zoomScale == zoom)
        viewport.toggleZoom(at: .zero, animated: false)
        precondition(viewport.zoomScale == 1 && viewport.contentOffset == .zero)
        viewport.show(photo(100, 400))
        viewport.layoutIfNeeded()
        precondition(viewport.picture.frame.width == 211 && viewport.picture.frame.midX == 195)
        viewport.accessibilityIncrement()
        precondition(viewport.zoomScale == 2)
        viewport.accessibilityDecrement()
        precondition(viewport.zoomScale == 1)
        viewport.frame = CGRect(x: 0, y: 0, width: 844, height: 390)
        viewport.layoutIfNeeded()
        precondition(viewport.picture.frame.height == 390 && viewport.picture.frame.midX == 422)
    }
}
`);
    const binary = join(directory, 'check');
    const sdk = Bun.spawnSync(['xcrun', '--sdk', 'iphonesimulator', '--show-sdk-path']).stdout.toString().trim();
    const compile = Bun.spawnSync(['xcrun', '--sdk', 'iphonesimulator', 'swiftc', '-sdk', sdk,
      '-target', 'arm64-apple-ios17.0-simulator', resolve(import.meta.dir, '../apps/multiplexer/modules/apple/PhotoScrollView.swift'),
      fixture, '-o', binary]);
    if (compile.exitCode !== 0) throw new Error(compile.stderr.toString());
    const result = Bun.spawnSync(['xcrun', 'simctl', 'spawn', simulator!, binary]);
    if (result.exitCode !== 0) throw new Error(result.stderr.toString());
  } finally {
    rmSync(directory, { recursive: true, force: true });
  }
});
