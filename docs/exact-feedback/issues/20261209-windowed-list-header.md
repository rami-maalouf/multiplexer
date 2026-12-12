# A fixed header over a windowed list

**Status:** Open
**Systems:** Apple lists, layout
**Severity:** P3
**Author:** External app development team (original author unrecorded)
**Date:** 2026-12-09

**Observed** on iOS at the integration based on `94b8671f70`, 2026-12-09.

A plain list accepts a sticky header, optional pinned content and keyed rows.
On an interactive return to a list with 180 rows, UIKit attached the offscreen
views and the host refreshed their accessibility properties before the first
moving frame. A windowed list reduced the stall, but its compiler requires one
direct keyed loop and one in-flow root per row. A sticky header inside one such
row can stick only within its own row.

A header outside the scroll view, measured with the element's resize event,
reserved its actual height inside the first collection item. That item also
held the scrolling pins. A keyed scroll to it worked after it had unmounted.
A header slot that reserves its own height and stays above the scrolling rows,
or a recipe showing these pieces together, would save layout and gesture checks.
