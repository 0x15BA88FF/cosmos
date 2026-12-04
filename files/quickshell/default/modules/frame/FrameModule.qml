import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import QtQuick.Shapes

import "../../config"

PanelWindow {
  id: frame
  anchors { top: true; bottom: true; left: true; right: true }
  color: "transparent"
  exclusionMode: ExclusionMode.Ignore
  WlrLayershell.namespace: "cosmos-frame"

  // Toggled via IPC
  property bool shown: true

  // 0 = collapsed frame: no thickness, square corners (nothing drawn).
  // 1 = final frame: full border thickness, rounded corners.
  property real progress: 0

  // Stay mapped while the exit animation plays, then unmap.
  visible: shown || progress > 0

  NumberAnimation {
    id: progressAnim
    target: frame
    property: "progress"
    duration: Config.durationReveal
    to: 1 // default endpoint for the intro; onShownChanged overrides both ends
    easing.type: Config.easingStandard
  }

  onShownChanged: {
    progressAnim.stop()
    progressAnim.from = progress // resume from wherever it currently is
    progressAnim.to = shown ? 1 : 0
    progressAnim.easing.type = shown ? Easing.OutCubic : Easing.InCubic
    progressAnim.start()
  }

  Component.onCompleted: progressAnim.start() // intro: 0 -> 1

  IpcHandler {
    target: "frame"

    function display(): void { frame.shown = true; }

    function hide(): void { frame.shown = false; }

    function toggle(): void { frame.shown = !frame.shown; }

    function isVisible(): bool { return frame.shown; }
  }

  // The frame is drawn over the whole screen but takes no input, so
  // clicks pass through to the windows underneath it
  mask: Region {}

  Shape {
    anchors.fill: parent
    preferredRendererType: Shape.CurveRenderer
    ShapePath {
      id: path
      strokeWidth: -1
      fillColor: Config.frameColor
      fillRule: ShapePath.OddEvenFill

      // Hole starts as the whole screen (with square corners) and shrinks
      // to its final inset/radius, so the border sweeps in from the outer
      // edges while the corners round off.
      property real inset: frame.progress * Config.frameBorder
      property real x0: inset
      property real y0: inset
      property real x1: frame.width - inset
      property real y1: frame.height - inset
      property real r: frame.progress * Config.cornerRadius

      startX: 0; startY: 0
      PathLine { x: frame.width; y: 0 }
      PathLine { x: frame.width; y: frame.height }
      PathLine { x: 0; y: frame.height }
      PathLine { x: 0; y: 0 }
      PathMove { x: path.x0 + path.r; y: path.y0 }
      PathLine { x: path.x1 - path.r; y: path.y0 }
      PathArc  { x: path.x1; y: path.y0 + path.r; radiusX: path.r; radiusY: path.r }
      PathLine { x: path.x1; y: path.y1 - path.r }
      PathArc  { x: path.x1 - path.r; y: path.y1; radiusX: path.r; radiusY: path.r }
      PathLine { x: path.x0 + path.r; y: path.y1 }
      PathArc  { x: path.x0; y: path.y1 - path.r; radiusX: path.r; radiusY: path.r }
      PathLine { x: path.x0; y: path.y0 + path.r }
      PathArc  { x: path.x0 + path.r; y: path.y0; radiusX: path.r; radiusY: path.r }
    }
  }
}
