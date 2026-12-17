import { cpSync, readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';

// retain the shipping screens and actions. replace only the system calls missing from current exact.
export function adaptSystem(dir: string) {
  const manifest = join(dir, 'app.json');
  const config = JSON.parse(readFileSync(manifest, 'utf8'));
  const packages = (config.packages ?? []).filter((id: string) => id !== '@exact/notifications');
  config.packages = [...new Set([...packages, '@exact/clipboard', 'local/alerts', 'local/pasteboard'])];
  config.grants = [...new Set([...(config.grants ?? []), 'clipboard.write', 'notifications.deliver'])];
  writeFileSync(manifest, JSON.stringify(config, null, 2) + '\n');
  for (const name of ['alerts', 'pasteboard']) {
    cpSync(join(import.meta.dir, name), join(dir, 'modules', name), { recursive: true });
  }
  cpSync(join(import.meta.dir, '../../../apps/mux3/modules/apple/ClipboardPhoto.swift'),
    join(dir, 'modules/pasteboard/ios/ClipboardPhoto.swift'));

  function patch(file: string, replacements: [string | RegExp, string][]) {
    const path = join(dir, file);
    let source = readFileSync(path, 'utf8');
    for (const [pattern, replacement] of replacements) {
      const next = source.replace(pattern, replacement);
      if (next === source) throw new Error(`expected ${pattern} in ${file}`);
      source = next;
    }
    writeFileSync(path, source);
  }

  patch('app.contract', [
    ['  resource notifications = notificationStatus() as shape NotificationStatus',
      '  resource notifications = notificationSettings() as shape NotificationStatus else empty(state="unknown")'],
    ['use ClipboardItem from "@exact/clipboard"\n', ''],
    ['use notificationclick, requestNotificationPermission, notificationStatus, NotificationStatus from "@exact/notifications"',
      'use requestNotificationPermission, notificationSettings, NotificationStatus from "local/alerts"'],
    ['  mutation askedNotifications as shape NotificationStatus', `  mutation askedNotifications as shape NotificationStatus refreshes notifications
  task updatePermission when page.visibilityState == "visible":
    after(1, readNotificationPermission)
  action readNotificationPermission:
    refresh notifications`],
    ['      notificationclick=openReminder\n', ''],
  ]);
  // exact 3 requires the presentation to start in the same user action as the tap.
  // let the provider try universal links first and keep the safari fallback in that call.
  patch('details-members.contract', [
    ['"@exact/in-app-browser"', '"local/alerts"'],
    ['use VideoFile, AppLink from', 'use VideoFile from'],
    [/  mutation appLinked[^]*?  \/\/ the line is/, '  // the line is'],
    ['send appLinked = openInApp(url)', 'send browsed = openBrowser(url=url)'],
    [/  \/\/ no app took the link:[^]*?send browsed = openBrowser\(url=unclaimedLink\)\n/, ''],
  ]);
  patch('remind-members.contract', [
    ['NotificationEvent from "@exact/notifications"', 'notificationTaps, NotificationEvent from "local/alerts"'],
    ['  mutation notificationTarget', `  mutation reminderUpdated as shape bool queue refreshes notifications
  mutation notificationTarget`],
    ['          showNotification(', '          send reminderUpdated = showNotification('],
    ['    closeNotification(', '    send reminderUpdated = closeNotification('],
    [/  action openReminder\([^]*?  action afterNotificationTarget:/, `  resource tapped = notificationTaps() as shape NotificationEvent else empty()
  state lastTapToken = ""
  task routeNotification when tapped.token != "" && tapped.token != lastTapToken && session.resolved key=tapped.token:
    after(1, openReminder)
  action openReminder:
    lastTapToken = tapped.token
    if session.userId != "":
      send notificationTarget = resolveNotification(tapped.tag, tapped.data)
  action afterNotificationTarget:`],
  ]);
  patch('app.ts', [
    ["import { ClipboardItem, write } from '@exact/clipboard';", "import { copyCachedPhoto } from 'local/pasteboard';"],
    ["from '@exact/notifications';", "from 'local/alerts';"],
    ['notificationStatus({})', 'notificationStatus()'],
    ['clearAppBadge({})', 'clearAppBadge()'],
    ['desktopDelivery.send(notices, generation, showNotification)', 'desktopDelivery.send(notices, generation, notice => showNotification({ ...notice, showTrigger: 0 }))'],
    [/    await storage\.fs\.mkdir\('app:\/tmp\/copy'[^]*?await write\(\[new ClipboardItem[^]*?\]\);/,
      '    await copyCachedPhoto({ path: photo.path });'],
  ]);
}
