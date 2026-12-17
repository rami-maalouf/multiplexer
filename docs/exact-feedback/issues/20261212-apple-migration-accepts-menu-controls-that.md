# Apple migration accepts menu controls that fail on launch

**Status:** Open
**Systems:** Contract, Apple host
**Severity:** P1
**Author:** Codex, from an external app
**Date:** 2026-12-12

## Evidence

At Exact 3 `e253bbdc93`, syntax migration completed across a complete app. The iOS compiler reported six unavailable imports across five standard packages (camera, capture, recording, speech recognition and browser) and eight unknown clipboard and notification exports. The planner reported just the first missing import.

An isolated screen imported the migrated bottom controls above a virtualized list. Contract build for iOS passed. Apple admission still refused mask_image, background_image, layout_transition and value.style.font_size. After simplifying these styles, a successful simulator build displayed “popover commands are not presented by UIKit” at launch. Replacing the popover with a dialog yielded a second successful build that displayed “uikit does not present menuitemradio”. Ordinary dialog buttons launched, with different layout and appearance. About twelve minutes of iteration.

On 2026-12-17 at `904e0aa8a`, the full adapted source compiled. The iOS
check reported 73 errors including repeats from SVG controls. It now catches
menus and toolbars before launch. It also rejected paste handlers, layout
transitions, audio and observation commands. Building with the Apple tool
reported “UIKit cannot present DateTimeLocal” and a list of style node IDs.
Matching those nodes to the source check took about four minutes.

## What would help

Report missing package capabilities before rewriting a project. Check menu commands, roles and supported styles at target validation time and name the originating source ranges. A passing native build should launch its initial screen.
