import Foundation
import AVFoundation

/// Plays imported MIDI files with AVMIDIPlayer and the system's default sound bank.
public final class MidiSoundManager {
    public static let shared = MidiSoundManager()
    public static func getInstance() -> MidiSoundManager { shared }

    public private(set) var instrument: MusicalInstrument = .acousticGrandPiano
    public private(set) var tempo: Float = 60
    public private(set) var volume: Float = 1
    public var startedSoundfilePaths: Set<SoundFilePathWithSprite> = []
    public private(set) var midiPlayers: [SoundPlaybackState] = []

    public func setTempo(_ value: Float) { tempo = max(1, value) }
    public func setVolume(_ value: Float) { volume = max(0, min(1, value)) }

    public func playSoundFile(_ path: String, _ sprite: Sprite) {
        playSoundFileWithStartTime(path, sprite, 0)
    }

    public func playSoundFileWithStartTime(_ path: String, _ sprite: Sprite, _ offsetMilliseconds: Int) {
        stopSameSoundInSprite(path, sprite)
        guard FileManager.default.fileExists(atPath: path) else { return }
        guard let bankURL = resolveSoundBankURL() else {
            NSLog("Catroid MIDI: add a SoundFont2/DLS bank (for example catroid_gm.sf2) to the app bundle or Documents/soundfonts.")
            return
        }
        guard let player = try? AVMIDIPlayer(contentsOf: URL(fileURLWithPath: path), soundBankURL: bankURL) else {
            NSLog("Catroid MIDI: failed to open MIDI file or sound bank at %@", bankURL.path)
            return
        }

        player.prepareToPlay()
        player.currentPosition = max(0, Double(offsetMilliseconds) / 1000.0)

        // Match Android's bounded MIDI-player pool and discard completed player state.
        midiPlayers.removeAll { !$0.isPlaying && !($0.midiPlayer?.isPlaying ?? false) }
        guard midiPlayers.count < 15 else { return }

        let state = SoundPlaybackState(isPlaying: true, startedBySprite: sprite,
                                       pathToSoundFile: path, currentPosition: Float(player.currentPosition))
        state.midiPlayer = player
        midiPlayers.append(state)
        startedSoundfilePaths.insert(SoundFilePathWithSprite(soundFilePath: path, sprite: sprite))

        player.play { [weak state] in
            state?.isPlaying = false
            state?.currentPosition = 0
        }
        state.isPlaying = player.isPlaying
    }

    public func stopSoundFile(_ path: String, _ sprite: Sprite) {
        stopSameSoundInSprite(path, sprite)
    }

    public func stopSameSoundInSprite(_ path: String, _ sprite: Sprite) {
        for state in midiPlayers where state.startedBySprite === sprite && state.pathToSoundFile == path {
            guard let player = state.midiPlayer, player.isPlaying else { continue }
            player.stop()
            state.isPlaying = false
            state.currentPosition = 0
        }
    }

    public func stopAllSounds() {
        for state in midiPlayers where state.midiPlayer?.isPlaying == true {
            state.midiPlayer?.stop()
            state.isPlaying = false
            state.currentPosition = 0
        }
    }

    public func isSoundInSpritePlaying(_ sprite: Sprite, _ path: String) -> Bool {
        for state in midiPlayers where state.startedBySprite === sprite && state.pathToSoundFile == path {
            if let player = state.midiPlayer {
                state.currentPosition = Float(player.currentPosition)
                state.isPlaying = player.isPlaying
                return player.isPlaying
            }
            return state.isPlaying
        }
        return false
    }

    private func resolveSoundBankURL() -> URL? {
        let names = ["catroid_gm", "GeneralUserGS", "GeneralUser", "gs_instruments", "FluidR3_GM"]
        let extensions = ["sf2", "dls"]

        for name in names {
            for fileExtension in extensions {
                if let url = Bundle.main.url(forResource: name, withExtension: fileExtension) {
                    return url
                }
                if let url = Bundle.main.url(forResource: name, withExtension: fileExtension, subdirectory: "assets") {
                    return url
                }
            }
        }

        if let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
            for folder in [documents, documents.appendingPathComponent("soundfonts", isDirectory: true)] {
                for name in names {
                    for fileExtension in extensions {
                        let url = folder.appendingPathComponent("\(name).\(fileExtension)")
                        if FileManager.default.fileExists(atPath: url.path) { return url }
                    }
                }
            }
        }
        return nil
    }

    public func playNoteForBeats(_ midiValue: Int, _ beats: Float) { }
    public func playDrumForBeats(_ drum: Drum, _ beats: Float, _ sprite: Sprite) { }

    public func getDurationForBeats(_ beats: Float) -> Double {
        return Double(max(0, beats)) * 60_000.0 / Double(max(1, tempo))
    }

    public func setInstrument(_ instrument: MusicalInstrument) {
        self.instrument = instrument
    }

    private init() {}
}
