import AVFoundation
import Foundation

/// Short dictation cue tones (start, stop, cancel, error).
final class Sounds {
    private var players: [String: AVAudioPlayer] = [:]

    init() {
        for name in ["start", "stop", "cancel", "error"] {
            guard let url = Bundle.main.url(forResource: name, withExtension: "wav", subdirectory: "sounds"),
                  let player = try? AVAudioPlayer(contentsOf: url)
            else {
                Log.write("sound \(name) missing")
                continue
            }
            player.volume = 0.7
            player.prepareToPlay()
            players[name] = player
        }
    }

    func play(_ name: String) {
        guard let player = players[name] else { return }
        player.currentTime = 0
        player.play()
    }
}
