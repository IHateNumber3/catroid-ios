import Foundation

/// Native Catrobat sound playback brick.
/// The selected SoundInfo belongs to the owning Sprite's soundList and is resolved
/// by the archive codec when a project is loaded.
open class PlaySoundBrick: BrickBaseType {
    public var sound: SoundInfo?

    public required init() {
        super.init()
    }

    open override func copyState(from other: BrickBaseType) {
        super.copyState(from: other)
        if let other = other as? PlaySoundBrick {
            sound = other.sound
        }
    }

    open override func addActionToSequence(sprite: Sprite, sequence: ScriptSequenceAction) {
        guard let sound = sound,
              sprite.soundList.contains(where: { $0 === sound }) else { return }
        sequence.addAction(sprite.actionFactory.createPlaySoundAction(sprite, sound))
    }
}
