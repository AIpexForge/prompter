@preconcurrency import AVFoundation
import Observation

/// A camera or mic as shown in the pickers.
struct DeviceInfo: Identifiable, Hashable, Sendable {
    /// For mics: builtIn = the Mac's mic, external = a USB mic, other = Continuity / Bluetooth / virtual.
    enum Kind: Sendable { case continuity, builtIn, external, other }
    let id: String          // AVCaptureDevice.uniqueID
    let name: String
    let kind: Kind
}

/// Pure choice of the default device (testable without AVFoundation).
enum DeviceDefaults {
    static func pickCamera(saved: String?, available: [DeviceInfo]) -> DeviceInfo? {
        if let s = saved, let d = available.first(where: { $0.id == s }) { return d }
        return available.first { $0.kind == .continuity } ?? available.first { $0.kind == .builtIn } ?? available.first
    }
    static func pickMic(saved: String?, available: [DeviceInfo]) -> DeviceInfo? {
        if let s = saved, let d = available.first(where: { $0.id == s }) { return d }
        return available.first { $0.kind == .external } ?? available.first { $0.kind == .builtIn } ?? available.first
    }
    /// Mic kind from `AVCaptureDevice.transportType` (a four-character code).
    static func micKind(transportType: Int32) -> DeviceInfo.Kind {
        switch transportType {
        case 0x626C_746E: .builtIn    // 'bltn'
        case 0x7573_6220: .external   // 'usb ' (the DJI Mic 3 receiver)
        default: .other               // Continuity (iPhone mic), Bluetooth, virtual devices
        }
    }
}

/// Lists cameras and mics and keeps the lists live on hot-plug.
@MainActor @Observable
final class DeviceCatalog {
    private(set) var cameras: [DeviceInfo] = []
    private(set) var mics: [DeviceInfo] = []
    /// Called after the lists change because a device was plugged in or removed.
    @ObservationIgnored var onChange: (() -> Void)?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    init() {
        refresh()
        let nc = NotificationCenter.default
        for name in [AVCaptureDevice.wasConnectedNotification, AVCaptureDevice.wasDisconnectedNotification] {
            observers.append(nc.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh(); self?.onChange?() }
            })
        }
    }

    func refresh() {
        let video = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.continuityCamera, .builtInWideAngleCamera, .external],
            mediaType: .video, position: .unspecified).devices
        cameras = video.map { d in
            DeviceInfo(id: d.uniqueID, name: d.localizedName,
                       kind: d.deviceType == .continuityCamera ? .continuity
                           : d.deviceType == .builtInWideAngleCamera ? .builtIn : .external)
        }
        let audio = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.microphone, .external], mediaType: .audio, position: .unspecified).devices
        mics = audio.map { d in
            DeviceInfo(id: d.uniqueID, name: d.localizedName, kind: DeviceDefaults.micKind(transportType: d.transportType))
        }
    }

    static func device(id: String) -> AVCaptureDevice? { AVCaptureDevice(uniqueID: id) }
}
