#!/usr/bin/env bash
#
# Demo notifications for the island's notification view.
#
# Sends a spread of notifications chosen to exercise every branch the cards and
# the panel actually have: grouping, the three urgencies, action rows of
# different widths, an image preview, summary and body elision, a missing icon,
# and an app with no desktop entry at all.
#
#   scripts/notify-demo.sh            # fill the panel and open it (default)
#   scripts/notify-demo.sh panel      #   "
#   scripts/notify-demo.sh toasts     # three arriving toasts, panel closed
#   scripts/notify-demo.sh critical   # one critical, which never self-expires
#   scripts/notify-demo.sh clear      # dismiss everything clearAll will take
#   scripts/notify-demo.sh reset      # ...including criticals, for a clean slate
#   scripts/notify-demo.sh count      # what the service is holding
#
# Why `panel` opens the panel *first*: NotificationService.shouldToast() returns
# false while the panel is open, so notifications sent then go straight into the
# panel instead of becoming toasts. A toast that times out calls expire() on its
# notification, which drops it from the tracked set — so filling the panel with
# the panel closed would have most of the demo delete itself after 5 seconds.

set -euo pipefail

QS_CONFIG="${QS_CONFIG:-default}"
DEST=org.freedesktop.Notifications
PATH_=/org/freedesktop/Notifications

qs() { quickshell -c "$QS_CONFIG" ipc call "$@" 2>/dev/null; }

# Pick an image that actually exists, for the preview-image card
IMAGE=""
for candidate in \
  "$HOME/Pictures/Wallpapers/NGC7293.jpg" \
  "$HOME/Pictures/Wallpapers/the-architects-dream.jpg" \
  "$(dirname "$0")/../files/quickshell/wallpapers/NGC7293.jpg"
do
  [ -f "$candidate" ] && { IMAGE="$candidate"; break; }
done

# notify <app> <icon/desktop-entry> <summary> <body> <urgency 0|1|2> <actions-csv> [image]
#
# urgency: 0 low, 1 normal, 2 critical. Critical cards are tinted and bordered
# red and never auto-dismiss. actions-csv is "key,Label,key2,Label2" or "".
notify() {
  local app="$1" icon="$2" summary="$3" body="$4" urgency="$5" actions="$6" image="${7:-}"

  local -a action_arg=(array:string:)
  if [ -n "$actions" ]; then action_arg=("array:string:$actions"); fi

  # Hint keys and string values go in *bare*, without quotes.
  #
  # Inline in a command, the shell strips the quotes before dbus-send sees
  # them; built up in a variable like this, they survive — and dbus-send then
  # takes the key as the literal `"urgency"`, which matches no hint in the
  # spec. The hint is accepted and silently ignored, so every notification came
  # out at normal urgency and nothing was ever critical. Bare keys avoid the
  # whole problem. (A value containing spaces would need rethinking; none of
  # the paths used here do.)
  local hints="dict:string:variant:urgency,byte:$urgency,desktop-entry,string:$icon"
  if [ -n "$image" ]; then
    hints="$hints,image-path,string:$image"
  fi

  # expire_timeout 0 = "no expiry requested"; the shell then applies its own
  # per-urgency toast lifetime, and critical notifications never expire.
  dbus-send --session --print-reply=literal --dest="$DEST" "$PATH_" \
    "$DEST.Notify" \
    "string:$app" uint32:0 "string:$icon" "string:$summary" "string:$body" \
    "${action_arg[@]}" "$hints" int32:0 >/dev/null
  sleep 0.12
}

fill() {
  # --- a group: three from one app, so the card stacks with a +2 badge and a
  # --- chevron that expands the group in the panel
  notify "Ghostty" "com.mitchellh.ghostty" \
    "Build finished" "cargo build --release completed in 48s" 1 ""
  notify "Ghostty" "com.mitchellh.ghostty" \
    "Tests passed" "214 passed, 0 failed, 3 skipped" 0 ""
  notify "Ghostty" "com.mitchellh.ghostty" \
    "Deploy ready" "Artifacts uploaded and tagged v2.4.0." 1 \
    "deploy,Deploy,logs,View logs"

  # --- critical: red tint, red border, never self-dismisses
  notify "Zotero" "zotero" \
    "Sync conflict" \
    "Two versions of “Attention Is All You Need” differ. Resolve before the next sync or local changes are discarded." \
    2 "keep,Keep mine,theirs,Keep remote,merge,Merge"

  # --- three actions: exercises the action row's Flow wrapping
  notify "Nautilus" "org.gnome.Nautilus" \
    "Copy complete" "18 files copied to /mnt/backup/2026-12" 1 \
    "open,Open folder,undo,Undo,trash,Delete originals"

  # --- image preview: shown in the panel, deliberately not in toasts
  if [ -n "$IMAGE" ]; then
    notify "Obsidian" "obsidian" \
      "Attachment added" "Pasted an image into Research/Planetary nebulae." 1 \
      "open,Open note" "$IMAGE"
  fi

  # --- summary long enough to need its two-line elide, body long enough to
  # --- need the panel's eight-line clamp
  notify "Helium" "helium" \
    "Download finished: planetary-nebula-survey-2026-final-revision-with-appendices.pdf" \
    "Saved to ~/Downloads. This body is deliberately long so the card has to wrap and then elide: the toast clamps the body to two lines while the panel allows up to eight, so the same notification should look different in the two surfaces. Keep reading to confirm the clamp actually engages rather than the card growing without limit." \
    1 "open,Open,reveal,Show in files"

  # --- no body at all: summary-only card
  notify "Obsidian" "obsidian" "Vault synced" "" 0 ""

  # --- low urgency, single action
  notify "Zotero" "zotero" "1 new item in My Library" "Imported from DOI 10.1038/s41550-026-02194-4" 0 \
    "view,View"

  # --- an app with no desktop entry and a bogus icon name: should fall back to
  # --- the generic bell badge
  notify "backup-daemon" "backup-daemon" \
    "Snapshot created" "btrfs snapshot @home-2026-12-02 (incremental, 412 MiB)" 1 ""
}

case "${1:-panel}" in
  panel)
    qs notifications open >/dev/null
    sleep 0.4
    fill
    sleep 0.3
    echo "panel: $(qs notifications count)"
    echo "Panel is open. Expand the Ghostty group with its chevron; the critical"
    echo "Zotero card stays until acted on. 'clear' removes everything."
    ;;
  toasts)
    qs notifications close >/dev/null
    sleep 0.4
    # Config.notificationMaxToasts caps the visible stack at 3
    notify "Ghostty" "com.mitchellh.ghostty" "Build finished" "cargo build --release completed in 48s" 1 ""
    notify "Nautilus" "org.gnome.Nautilus" "Copy complete" "18 files copied to /mnt/backup" 1 "open,Open folder,undo,Undo"
    notify "Zotero" "zotero" "Sync conflict" "Resolve before the next sync." 2 "keep,Keep mine,theirs,Keep remote"
    echo "toasts: $(qs notifications count)"
    ;;
  critical)
    notify "Zotero" "zotero" "Sync conflict" \
      "Two versions differ. Resolve before the next sync." 2 "keep,Keep mine,theirs,Keep remote"
    echo "critical: $(qs notifications count)"
    ;;
  clear)
    qs notifications clearAll >/dev/null
    sleep 0.4
    echo "after clear: $(qs notifications count)"
    echo "(clearAll keeps critical notifications by design — use 'reset' to drop those too)"
    ;;
  reset)
    # clearAll intentionally spares critical notifications, and the server is
    # created with keepOnReload so they also survive a config reload — while a
    # D-Bus CloseNotification on them is not honoured. dismissAll is the
    # service's own escape hatch and takes criticals too.
    qs notifications dismissAll >/dev/null
    sleep 0.5
    echo "after reset: $(qs notifications count)"
    ;;
  count)
    qs notifications count
    ;;
  *)
    sed -n '3,26p' "$0" | sed 's/^# \{0,1\}//'
    exit 1
    ;;
esac
