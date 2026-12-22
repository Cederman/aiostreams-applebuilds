import AVFoundation

/**
 * Whether the output takes the binaural mix (Settings > Audio > Binaural for headphones): Bluetooth and
 * other headphones do. Headphones with Spatial Audio on (AirPods and Beats that have it) don't, as tvOS
 * renders surround on them itself with Apple's head tracking, which a stereo mix would replace. HDMI,
 * AirPlay and the rest don't. The same rule as the iOS app's `PlayerChannel`.
 */
struct BinauralOutput: Equatable {
    let takesBinaural: Bool
    /// Why not, for the log; empty when it does.
    let reason: String

    /// Before the first read lands: no binaural, as for a route in transition.
    static let unread = BinauralOutput(takesBinaural: false, reason: "output not read yet")

    private static let headphones: Set<AVAudioSession.Port> = [.headphones, .bluetoothA2DP, .bluetoothLE, .usbAudio]
    /// Every `AVAudioSession` getter is a synchronous call to the audio server, which blocked the main thread
    /// 2.5 to 5.5 s while a route renegotiates (AetherEngine AE#1287), so the route is read here. Serial, so
    /// reads land in order.
    private static let queue = DispatchQueue(label: "aiostreams.binaural-output", qos: .utility)

    /// Reads the output off the main thread, then calls `then` on the main queue.
    static func read(then: @escaping (BinauralOutput) -> Void) {
        queue.async {
            let output = check(AVAudioSession.sharedInstance().currentRoute.outputs)
            DispatchQueue.main.async { then(output) }
        }
    }

    static func check(_ outputs: [AVAudioSessionPortDescription]) -> BinauralOutput {
        guard let port = outputs.first else { return BinauralOutput(takesBinaural: false, reason: "no output") }
        guard headphones.contains(port.portType) else {
            return BinauralOutput(takesBinaural: false, reason: "output is \(port.portType.rawValue)")
        }
        // By what the headphones do, not who made them: AirPods and Beats without Spatial Audio (AirPods 1st and 2nd
        // generation, Beats Solo3) or with it turned off in Control Center get binaural like any other headphones.
        if port.isSpatialAudioEnabled {
            return BinauralOutput(takesBinaural: false, reason: "\(port.portName) has Spatial Audio on")
        }
        return BinauralOutput(takesBinaural: true, reason: "")
    }
}
