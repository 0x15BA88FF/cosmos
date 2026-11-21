pragma Singleton

import Quickshell
import QtQuick

Singleton {
  readonly property string wallpaperPath: "file://" + Quickshell.env("HOME") + "/Pictures/Wallpapers/the-architects-dream.jpg"

  readonly property int outerGap: 8
  readonly property int cornerRadius: 18

  // Width every alert card gets: the island's pill width while it hosts the
  // actions row, so alerts come out the same width as the actions island and
  // line up with it. Heights stay content-driven for now
  readonly property int alertWidth: 330

  // The island's animation duration; its reset-on-hide timer waits for it
  readonly property int animationDuration: 250

  // crossfade duration for wallpaper changes
  readonly property int wallpaperCrossfadeDuration: 500

  readonly property color backgroundColor: "#000"
  readonly property color foregroundColor: "#fff"

  readonly property color dangerColor: "#ef4444"

  readonly property color greenColor: "#22c55e"
  readonly property color amberColor: "#ffb454"
  readonly property color blueColor: "#5b6cff"

  // Volume OSD accent: the speaker icon and the bar's fill
  readonly property color purpleColor: "#8b7cf7"

  // Battery alert thresholds as fractions of full charge
  readonly property real batteryLowLevel: 0.20
  readonly property real batteryCriticalLevel: 0.10

  // Charge-limit alert level; the alert fires once per charge session
  // when the level reaches it on AC. 0 (or 1) disables it
  readonly property real chargeLimit: 0.80

  // Bluetooth peripheral battery warning, as a fraction of full charge.
  // Headphones and mice report their level over BlueZ; 20% matches the
  // laptop battery's low threshold
  readonly property real bluetoothLowLevel: 0.20

  readonly property int frameBorder: 4
  readonly property color frameColor: "#000"

  // Pinned applications for the applications view, as desktop entry ids
  readonly property var pins: [
    "com.mitchellh.ghostty",
    "helium",
    "org.gnome.Nautilus",
    "obsidian",
    "zotero",
  ]

  // pins resolved against the desktop entry database; ids that no longer
  // match an entry are dropped
  readonly property var pinnedApps: pins
      .map(id => DesktopEntries.applications.values.find(app => app.id === id))
      .filter(Boolean)
}
