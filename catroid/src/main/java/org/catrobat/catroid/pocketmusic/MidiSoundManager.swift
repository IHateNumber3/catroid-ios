import Foundation
import AVFoundation

/// Plays imported MIDI files and synthesizes note/drum bricks when no SoundFont is bundled.
public final class MidiSoundManager {
    public static let shared = MidiSoundManager()
    public static func getInstance() -> MidiSoundManager { shared }

    public private(set) var instrument: MusicalInstrument = .acousticGrandPiano
    public private(set) var tempo: Float = 60
    public private(set) var volume: Float = 1
    public var startedSoundfilePaths: Set<SoundFilePathWithSprite> = []
    public private(set) var midiPlayers: [SoundPlaybackState] = []

    private let sampleRate: Double = 44_100
    private var synthEngine: AVAudioEngine?

    public func setTempo(_ value: Float) {
        guard value.isFinite else { return }
        tempo = min(500, max(20, value))
    }

    public func setVolume(_ value: Float) {
        guard value.isFinite else { return }
        volume = max(0, min(1, value))
        midiPlayers.forEach { state in
            state.midiSynthPlayer?.volume = volume
        }
    }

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

        // Keep the same bounded pool as Android and discard completed entries.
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
            if let player = state.midiPlayer, player.isPlaying {
                player.stop()
                state.isPlaying = false
                state.currentPosition = 0
            }
        }
    }

    public func stopAllSounds() {
        for state in midiPlayers {
            if state.midiPlayer?.isPlaying == true {
                state.midiPlayer?.stop()
            }
            if let synthPlayer = state.midiSynthPlayer {
                synthPlayer.stop()
                synthEngine?.detach(synthPlayer)
                state.midiSynthPlayer = nil
            }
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

    /// Plays a pitched note for the requested number of beats.
    public func playNoteForBeats(_ midiValue: Int, _ beats: Float) {
        let duration = getDurationForBeats(beats) / 1000
        guard duration > 0, duration.isFinite else { return }

        let note = min(max(midiValue, instrument.lowestNote), instrument.highestNote)
        let frequency = 440.0 * pow(2.0, Double(note - 69) / 12.0)
        playSynthesizedSound(duration: duration, sprite: nil) { [sampleRate, volume, instrument] in
            Self.makeNoteBuffer(frequency: frequency, duration: duration, program: instrument.program,
                                volume: volume, sampleRate: sampleRate)
        }
    }

    /// Plays a General MIDI percussion note for the requested number of beats.
    public func playDrumForBeats(_ drum: Drum, _ beats: Float, _ sprite: Sprite) {
        let duration = getDurationForBeats(beats) / 1000
        guard duration > 0, duration.isFinite else { return }

        playSynthesizedSound(duration: duration, sprite: sprite) { [sampleRate, volume] in
            Self.makeDrumBuffer(note: drum.midiNote, duration: duration,
                                volume: volume, sampleRate: sampleRate)
        }
    }

    public func getDurationForBeats(_ beats: Float) -> Double {
        guard beats.isFinite, beats > 0 else { return 0 }
        return Double(beats) * 60_000.0 / Double(tempo)
    }

    public func setInstrument(_ instrument: MusicalInstrument) {
        self.instrument = instrument
    }

    private func playSynthesizedSound(
        duration: Double,
        sprite: Sprite?,
        makeBuffer: () -> AVAudioPCMBuffer?
    ) {
        // Generate and attach audio nodes on the main queue, as Stage actions run there.
        let work = { [weak self] in
            guard let self else { return }
            self.midiPlayers.removeAll {
                !$0.isPlaying && !($0.midiPlayer?.isPlaying ?? false) &&
                !($0.midiSynthPlayer?.isPlaying ?? false)
            }
            guard self.midiPlayers.count < 15, let buffer = makeBuffer() else { return }

            let player = AVAudioPlayerNode()
            guard self.audioEngine(attaching: player, format: buffer.format) != nil else { return }

            let state = SoundPlaybackState(isPlaying: true, startedBySprite: sprite,
                                           pathToSoundFile: "", currentPosition: 0)
            state.midiSynthPlayer = player
            self.midiPlayers.append(state)

            player.scheduleBuffer(buffer) { [weak self, weak player, weak state] in
                DispatchQueue.main.async {
                    state?.isPlaying = false
                    state?.currentPosition = 0
                    if let player {
                        player.stop()
                        self?.synthEngine?.detach(player)
                    }
                    state?.midiSynthPlayer = nil
                }
            }
            player.play()
        }

        if Thread.isMainThread {
            work()
        } else {
            DispatchQueue.main.async(execute: work)
        }
    }

    private func audioEngine(attaching player: AVAudioPlayerNode, format: AVAudioFormat) -> AVAudioEngine? {
        let engine = synthEngine ?? AVAudioEngine()
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)

        if !engine.isRunning {
            engine.prepare()
            do {
                try engine.start()
            } catch {
                engine.detach(player)
                NSLog("Catroid MIDI: unable to start note synthesizer: %@", String(describing: error))
                return nil
            }
        }

        synthEngine = engine
        return engine
    }

    private static func makeNoteBuffer(
        frequency: Double,
        duration: Double,
        program: Int,
        volume: Float,
        sampleRate: Double
    ) -> AVAudioPCMBuffer? {
        let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!
        let frameCount = AVAudioFrameCount(min(sampleRate * min(duration, 120), Double(UInt32.max)))
        guard frameCount > 0, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount),
              let samples = buffer.floatChannelData?[0] else { return nil }

        buffer.frameLength = frameCount
        let actualDuration = Double(frameCount) / sampleRate
        let plucked = (0...15).contains(program) || (24...39).contains(program)
        let bright = (80...87).contains(program) || (8...15).contains(program)
        let gain = max(0, min(1, Double(volume))) * 0.22
        let twoPi = 2.0 * Double.pi

        for frame in 0..<Int(frameCount) {
            let time = Double(frame) / sampleRate
            let phase = twoPi * frequency * time
            let fundamental = sin(phase)
            let second = sin(phase * 2)
            let third = sin(phase * 3)
            let fourth = sin(phase * 4)

            let wave: Double
            switch program {
            case 0...7:
                wave = fundamental * 0.72 + second * 0.20 + third * 0.08
            case 8...15:
                wave = fundamental * 0.52 + second * 0.28 + third * 0.14 + fourth * 0.06
            case 16...23:
                wave = fundamental * 0.68 + second * 0.22 + third * 0.10
            case 24...39:
                wave = fundamental * 0.62 + second * 0.25 + third * 0.13
            case 40...55:
                wave = fundamental * 0.72 + second * 0.18 + third * 0.10
            case 56...79:
                wave = fundamental * 0.58 + second * 0.27 + third * 0.15
            case 80...87:
                wave = sin(phase) >= 0 ? 0.75 : -0.75
            case 88...103:
                wave = fundamental * 0.82 + sin(phase * 2.01) * 0.12 + third * 0.06
            default:
                wave = fundamental * 0.80 + second * 0.15 + third * 0.05
            }

            let attack = min(1, time / 0.012)
            let release = min(1, max(0, (actualDuration - time) / 0.045))
            let decay = plucked ? exp(-time * (bright ? 2.8 : 3.8)) : 1.0
            let vibrato = (40...79).contains(program) ? 1.0 + 0.0025 * sin(twoPi * 5.2 * time) : 1.0
            samples[frame] = Float(max(-1, min(1, wave * attack * release * decay * vibrato * gain)))
        }
        return buffer
    }

    private static func makeDrumBuffer(
        note: Int,
        duration: Double,
        volume: Float,
        sampleRate: Double
    ) -> AVAudioPCMBuffer? {
        let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!
        let frameCount = AVAudioFrameCount(min(sampleRate * min(duration, 120), Double(UInt32.max)))
        guard frameCount > 0, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount),
              let samples = buffer.floatChannelData?[0] else { return nil }

        buffer.frameLength = frameCount
        let gain = max(0, min(1, Double(volume))) * 0.30
        let isNoisy = [42, 44, 46, 49, 51, 52, 55, 57, 59, 69, 70, 73, 74, 80, 81].contains(note)
        var random: UInt32 = UInt32(note &* 7919 &+ 17)
        var previousNoise = 0.0

        for frame in 0..<Int(frameCount) {
            let time = Double(frame) / sampleRate
            random = random &* 1_664_525 &+ 1_013_904_223
            let noise = Double(Int32(bitPattern: random)) / Double(Int32.max)
            let decay = exp(-time * (isNoisy ? 13.0 : 7.0))
            let bodyFrequency = note <= 36 ? 58.0 : (note <= 50 ? 115.0 : 210.0)
            let body = sin(2 * Double.pi * bodyFrequency * time * (1 + exp(-time * 18) * 1.8))
            let transient = noise - previousNoise
            previousNoise = noise
            let raw = isNoisy ? transient * decay : (body * decay * 0.82 + noise * decay * 0.18)
            let attack = min(1, time / 0.002)
            let release = min(1, max(0, (duration - time) / 0.02))
            samples[frame] = Float(max(-1, min(1, raw * attack * release * gain)))
        }
        return buffer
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

    private init() {}
}
