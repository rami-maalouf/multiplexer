# a simulator launch can leave remote images waiting on local assets

**Status:** Open
**Systems:** Apple image loading, simulator launcher
**Severity:** P2
**Author:** External app development team (original author unrecorded)
**Date:** 2026-12-07

A simulator build launched with `ios --sim <id> --run` displayed a grid of gray placeholders.
The grid had result titles and interactive buttons. A search and a tap downloaded the selected
file. Changing the remote image format and moving the images outside their buttons did not help.

Runtime instrumentation showed that the host admitted the remote image URLs. A process sample
found both raster workers blocked in `FileHandle(forReadingFrom:)` on local icons. The paths
were under the build's `capture/assets` directory. The workers had not started a remote download.
Terminating the app and launching the same installed binary with `simctl launch` rendered the grid.
Observed on iOS Simulator 27.2 with the checkout in the user's Documents directory.

The launcher could use the installed bundle's assets for standalone runs. A diagnostic that
names the local asset delaying an unrelated remote image would also help.
