import AVFoundation
import FlowCore

@MainActor final class GentleChimePlayer: ChimePlaying {
    private var players: [Chime: AVAudioPlayer] = [:]

    func play(_ chime: Chime) {
        if players[chime] == nil {
            guard let player = try? AVAudioPlayer(data: Self.wav(chime)) else { return }
            player.volume = 0.45
            player.prepareToPlay()
            players[chime] = player
        }
        guard let player = players[chime] else { return }
        player.currentTime = 0
        player.play()
    }

    private static func wav(_ chime: Chime) -> Data {
        let rate = 22_050
        let length = chime == .focusReached ? 1.9 : 1.6
        let frames = Int(Double(rate) * length)
        var data = Data(capacity: 44 + frames * 2)
        func tag(_ value: String) { data.append(contentsOf: value.utf8) }
        func number<T: FixedWidthInteger>(_ value: T) {
            withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
        }
        tag("RIFF"); number(UInt32(36 + frames * 2)); tag("WAVE")
        tag("fmt "); number(UInt32(16)); number(UInt16(1)); number(UInt16(1))
        number(UInt32(rate)); number(UInt32(2 * rate)); number(UInt16(2)); number(UInt16(16))
        tag("data"); number(UInt32(frames * 2))
        for frame in 0..<frames {
            let t = Double(frame) / Double(rate)
            let sample: Double
            switch chime {
            case .focusReached:
                sample = tone(432, t, decay: 2.6)
            case .breakFinished:
                sample = 0.62 * tone(528, t, decay: 3.3) + 0.46 * tone(660, t - 0.18, decay: 3.6)
            }
            let release = min(1, (length - t) / 0.06)
            number(Int16(sample * release * 15_000))
        }
        return data
    }

    private static func tone(_ hz: Double, _ time: Double, decay: Double) -> Double {
        guard time > 0 else { return 0 }
        let phase = 2 * Double.pi * hz * time
        let attack = min(1, time / 0.035)
        let envelope = (0.5 - 0.5 * cos(.pi * attack)) * exp(-decay * time)
        return envelope * (sin(phase) + 0.13 * sin(2 * phase) + 0.045 * sin(3 * phase))
    }
}
