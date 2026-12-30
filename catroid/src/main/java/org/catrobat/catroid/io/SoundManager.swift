import Foundation
import AVFoundation

/// iOS sound playback manager. Tracks natural and explicit stops so wait blocks can finish.
public final class SoundManager: NSObject, AVAudioPlayerDelegate {
    public static let shared = SoundManager()
    public static func getInstance() -> SoundManager { shared }

    public var recentlyStoppedSoundfilePaths: Set<SoundFilePathWithSprite> = []
    public private(set) var mediaPlayers: [SoundPlaybackState] = []
    private var masterVolume: Float = 1
    public var volume: Float { masterVolume }

    public func setVolume(_ value: Float) {
        masterVolume = max(0, min(1, value))
        mediaPlayers.forEach { $0.audioPlayer?.volume = masterVolume }
    }

    public func playSoundFile(_ path: String, _ sprite: Sprite) {
        playSoundFileWithStartTime(path, sprite, 0)
    }

    public func playSoundFileWithStartTime(_ path: String, _ sprite: Sprite, _ offsetMilliseconds: Int) {
        stopSameSoundInSprite(path, sprite)
        let key = SoundFilePathWithSprite(soundFilePath: path, sprite: sprite)
        // A previous playback's stop notification must not finish a wait for this new playback.
        recentlyStoppedSoundfilePaths.remove(key)

        guard FileManager.default.fileExists(atPath: path),
              let player = try? AVAudioPlayer(contentsOf: URL(fileURLWithPath: path)) else { return }
        player.volume = masterVolume
        player.delegate = self
        player.prepareToPlay()
        player.currentTime = min(max(0, Double(offsetMilliseconds) / 1000.0), player.duration)
        let started = player.play()
        let state = SoundPlaybackState(isPlaying: started, startedBySprite: sprite,
                                       pathToSoundFile: path, currentPosition: Float(player.currentTime))
        state.audioPlayer = player
        mediaPlayers.append(state)
    }

    public func stopSoundFile(_ path: String, _ sprite: Sprite) {
        stopSameSoundInSprite(path, sprite)
    }

    /// Stops only the matching sound on the matching sprite, mirroring Android's stopSameSoundInSprite.
    public func stopSameSoundInSprite(_ path: String, _ sprite: Sprite) {
        let key = SoundFilePathWithSprite(soundFilePath: path, sprite: sprite)
        for state in mediaPlayers where state.startedBySprite === sprite && state.pathToSoundFile == path {
            guard let player = state.audioPlayer, player.isPlaying else { continue }
            player.stop()
            state.isPlaying = false
            state.currentPosition = 0
            recentlyStoppedSoundfilePaths.insert(key)
        }
    }

    public func stopAllSounds() {
        for state in mediaPlayers where state.audioPlayer?.isPlaying == true {
            state.audioPlayer?.stop()
            state.isPlaying = false
            state.currentPosition = 0
            if let sprite = state.startedBySprite {
                recentlyStoppedSoundfilePaths.insert(
                    SoundFilePathWithSprite(soundFilePath: state.pathToSoundFile, sprite: sprite)
                )
            }
        }
    }

    public func isSoundInSpritePlaying(_ sprite: Sprite, _ path: String) -> Bool {
        for state in mediaPlayers where state.startedBySprite === sprite && state.pathToSoundFile == path {
            if let player = state.audioPlayer {
                state.currentPosition = Float(player.currentTime)
                state.isPlaying = player.isPlaying
                return player.isPlaying
            }
            return state.isPlaying
        }
        return false
    }

    public func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        guard let state = mediaPlayers.first(where: { $0.audioPlayer === player }) else { return }
        state.isPlaying = false
        state.currentPosition = 0
        if let sprite = state.startedBySprite {
            recentlyStoppedSoundfilePaths.insert(
                SoundFilePathWithSprite(soundFilePath: state.pathToSoundFile, sprite: sprite)
            )
        }
    }

    public func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        guard let state = mediaPlayers.first(where: { $0.audioPlayer === player }) else { return }
        state.isPlaying = false
        state.currentPosition = 0
        if let sprite = state.startedBySprite {
            recentlyStoppedSoundfilePaths.insert(
                SoundFilePathWithSprite(soundFilePath: state.pathToSoundFile, sprite: sprite)
            )
        }
    }

    private override init() {
        super.init()
    }
}

public final class SoundPlaybackState {
    public var isPlaying: Bool
    public weak var startedBySprite: Sprite?
    public var pathToSoundFile: String
    public var currentPosition: Float
    public var audioPlayer: AVAudioPlayer?
    public var midiPlayer: AVMIDIPlayer?
    public var midiSynthPlayer: AVAudioPlayerNode?

    public init(isPlaying: Bool = false, startedBySprite: Sprite? = nil,
                pathToSoundFile: String = "", currentPosition: Float = 0) {
        self.isPlaying = isPlaying
        self.startedBySprite = startedBySprite
        self.pathToSoundFile = pathToSoundFile
        self.currentPosition = currentPosition
        self.audioPlayer = nil
        self.midiPlayer = nil
        self.midiSynthPlayer = nil
    }
}
