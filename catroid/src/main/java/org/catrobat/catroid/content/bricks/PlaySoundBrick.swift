import Foundation

/// Plays one of the audio assets attached to the owning sprite.
open class PlaySoundBrick: BrickBaseType {
    public var sound: SoundInfo?

    public required init() { super.init() }

    public convenience init(_ sound: SoundInfo) {
        self.init()
        self.sound = sound
    }

    open override func copyState(from other: BrickBaseType) {
        super.copyState(from: other)
        sound = (other as? PlaySoundBrick)?.sound
    }

    open override func addActionToSequence(sprite: Sprite, sequence: ScriptSequenceAction) {
        guard let sound, sprite.soundList.contains(where: { $0 === sound }) else { return }
        sequence.addAction(sprite.actionFactory.createPlaySoundAction(sprite, sound))
    }
}
