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

  // Two stacked images crossfade on wallpaper changes: the new wallpaper loads
  // into whichever layer is hidden while the old one stays on screen, and only
  // once it is decoded does that layer come to the front and fade in.
  //
  // Neither layer's source may be *bound* to the service. A binding is what
  // made this instant: the visible layer repainted with the new picture the
  // moment the choice changed, and the fade that followed — between two copies
  // of the same image — was invisible. Sources are assigned by hand.
  //
  // Only the layer coming in is animated. The one being left behind holds at
  // full opacity underneath it and is dropped to zero at the end, where the
  // drop cannot be seen. Fading the two in opposite directions instead would
  // sum to less than one in the middle of the transition and let `color` show
  // through as a dip in brightness.
  Item {
    id: crossfade
    anchors.fill: parent

    // Which layer is in front. The other one is where the next wallpaper
    // loads, and the two trade places on every change.
    property bool aOnTop: true

    // The layer holding a wallpaper that has been asked for but is not yet in
    // front — null when nothing is in flight. Also the guard that tells a
    // Ready status belonging to the change in flight from one belonging to a
    // load that has since been superseded.
    property Image incoming: null

    function front() { return aOnTop ? imageA : imageB; }
    function back() { return aOnTop ? imageB : imageA; }

    function show(source) {
      if (source === "")
        return;

      // While a fade is in flight the layer coming in is already in front of
      // the old one, so a second pick reuses it: the fade carries on into the
      // newer picture rather than dropping back to what is underneath.
      const layer = fade.running ? front() : back();

      incoming = layer;
      layer.source = source;

      // A cached image can arrive without ever emitting statusChanged — Ready
      // before the assignment and Ready after it — so the handler on each
      // layer is not enough on its own to bring that layer forward.
      if (layer.status === Image.Ready)
        settle(layer);
    }

    // Bring the loaded layer to the front and fade it in.
    function settle(layer) {
      if (layer !== incoming)
        return;

      incoming = null;

      // Already in front: this is the reuse case in `show`, where a pick
      // arrived while a fade was in flight. Either that fade is still running
      // and carries the new picture in with it, or it finished while the
      // picture was still decoding and the picture simply appears. The second
      // is a swap without a fade, and it is what two picks inside half a
      // second cost: a third layer to fade between is not worth having for it.
      //
      // Front and back must be read here rather than remembered from `show` —
      // a fade that finishes between the two is exactly how this layer came
      // to be in front.
      if (layer === front()) {
        if (!fade.running)
          layer.opacity = 1;
        return;
      }

      fade.outgoing = front();
      fade.target = layer;
      aOnTop = !aOnTop;
      fade.start();
    }

    NumberAnimation {
      id: fade

      // The layer left behind, held at full opacity for the length of the
      // fade so the two pictures always sum to a full one.
      property Image outgoing: null

      property: "opacity"
      from: 0
      to: 1
      duration: Config.wallpaperCrossfadeDuration
      easing.type: Config.easingStandard

      onFinished: if (fade.outgoing) fade.outgoing.opacity = 0;
    }

    Connections {
      target: WallpaperService
      function onEffectiveChanged() { crossfade.show(WallpaperService.effective); }
    }

    // The first wallpaper is assigned, not bound, for the reason above. It
    // appears without a fade: there is nothing to fade from.
    Component.onCompleted: imageA.source = WallpaperService.effective

    Image {
      id: imageA
      anchors.fill: parent
      fillMode: Image.PreserveAspectCrop
      cache: true
      asynchronous: true
      z: crossfade.aOnTop ? 1 : 0

      // Plain values rather than bindings: `fade` writes these, and an
      // animation that writes a bound property breaks the binding.
      opacity: 1

      onStatusChanged: if (status === Image.Ready) crossfade.settle(imageA)
    }

    Image {
      id: imageB
      anchors.fill: parent
      source: ""
      fillMode: Image.PreserveAspectCrop
      cache: true
      asynchronous: true
      z: crossfade.aOnTop ? 0 : 1

      opacity: 0

      onStatusChanged: if (status === Image.Ready) crossfade.settle(imageB)
    }
  }
}
