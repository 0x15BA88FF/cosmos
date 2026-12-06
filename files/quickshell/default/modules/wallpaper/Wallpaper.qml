import Quickshell
import Quickshell.Wayland
import QtQuick

import "../../config"
import "../../services"

PanelWindow {
  anchors { top: true; bottom: true; left: true; right: true }

  color: Config.backgroundColor
  exclusionMode: ExclusionMode.Ignore

  WlrLayershell.layer: WlrLayer.Background
  WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

  // Two stacked images crossfade on wallpaper changes: the new image loads
  // in the hidden layer while the old one stays visible, then fades in over
  // it once it's ready.
  Item {
    id: crossfade
    anchors.fill: parent

    property bool aOnTop: true
    property string pendingSource: ""

    function show(source) {
      const incoming = aOnTop ? imageB : imageA;
      pendingSource = source;
      if (incoming.source === source && incoming.status === Image.Ready) {
        // already loaded (e.g. cached): crossfade immediately
        aOnTop = !aOnTop;
        pendingSource = "";
        return;
      }
      incoming.source = source;
    }

    // watch the chosen wallpaper through a local property so the change
    // signal fires here
    property string watchedSource: WallpaperService.effective
    onWatchedSourceChanged: show(watchedSource)

    Image {
      id: imageA
      anchors.fill: parent
      source: WallpaperService.effective
      fillMode: Image.PreserveAspectCrop
      cache: true
      asynchronous: true
      z: crossfade.aOnTop ? 1 : 0
      opacity: crossfade.aOnTop ? 1 : 0
      Behavior on opacity {
        NumberAnimation {
          duration: Config.wallpaperCrossfadeDuration
          easing.type: Config.easingStandard
        }
      }
      onStatusChanged: if (status === Image.Ready && source === crossfade.pendingSource && !crossfade.aOnTop) {
        crossfade.aOnTop = true;
        crossfade.pendingSource = "";
      }
    }

    Image {
      id: imageB
      anchors.fill: parent
      source: ""
      fillMode: Image.PreserveAspectCrop
      cache: true
      asynchronous: true
      z: crossfade.aOnTop ? 0 : 1
      opacity: crossfade.aOnTop ? 0 : 1
      Behavior on opacity {
        NumberAnimation {
          duration: Config.wallpaperCrossfadeDuration
          easing.type: Config.easingStandard
        }
      }
      onStatusChanged: if (status === Image.Ready && source === crossfade.pendingSource && crossfade.aOnTop) {
        crossfade.aOnTop = false;
        crossfade.pendingSource = "";
      }
    }
  }
}
