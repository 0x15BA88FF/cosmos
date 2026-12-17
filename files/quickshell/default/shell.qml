import Quickshell

import "modules/alerts"
import "modules/dictation"
import "modules/frame"
import "modules/island"
import "modules/wallpaper"

// The launcher is no longer a module here. It used to be LauncherModule, a
// full-screen window of its own with a dimmed backdrop; it is now a surface
// inside the island (modules/island/views/LauncherView.qml), so the island
// morphs into it instead of a second window appearing over everything.
Scope {
    Wallpaper {}
    FrameModule {}
    IslandDim {}
    IslandModule {}
    AlertsModule {}

    // Last, so its layer surface is created after the island's. Both sit on the
    // overlay layer and neither takes the other's input — the dictation window
    // is masked down to its card — but the card should draw over the pill when
    // the two happen to overlap, and on this compositor that is decided by the
    // order the surfaces were made in.
    DictationOverlay {}
}
