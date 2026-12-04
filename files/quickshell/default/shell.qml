import Quickshell

import "modules/alerts"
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
}
