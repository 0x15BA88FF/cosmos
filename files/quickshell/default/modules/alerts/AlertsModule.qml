import QtQuick

import "../../services"
import "./views"

// Every alert the system defines, instantiated in one place: each alert
// lives in its own file in this directory, owns its content and registers
// itself with the AlertService. Adding an alert means adding a file here
// and listing it below
Item {
    // Suppress alert pushes while services settle on startup so the first
    // sync of battery, network, audio, etc. doesn't fire a burst of alerts
    Component.onCompleted: AlertService.startupSuppressed = true

    Timer {
        interval: 8000
        running: true
        repeat: false
        onTriggered: AlertService.startupSuppressed = false
    }

    BatteryConnectedView {}
    BatteryLowView {}
    BatteryCriticalView {}
    BatteryFullView {}
    BatteryLimitView {}
    BacklightView {}
    VolumeView {}
    MicView {}
    MicCaptureView {}
    CameraCaptureView {}
    ScreenCaptureView {}
    OutputDevicesView {}
    InputDevicesView {}
    CriticalWindowView {}
    KeyboardLayoutView {}
    KanataView {}
    TimerDoneView {}
    PomodoroPhaseView {}
    AlarmRingView {}
    KeyboardLockView {}
    HyprlandReloadView {}
    StorageDevicesView {}
    PowerProfileView {}
    LidClosedView {}
    LidOpenView {}
    WifiView {}
    WiredView {}
    InternetView {}
    AirplaneModeView {}
    BluetoothView {}
    HotspotView {}
    DisplayView {}
    ModeView {}
}
