import Foundation

/// Broadcasts a message and waits until all receiving scripts finish.
open class BroadcastWaitBrick: BroadcastBrick {
    public required init() { super.init() }

    public override init(_ message: String) {
        super.init(message)
    }

    open override func addActionToSequence(sprite: Sprite, sequence: ScriptSequenceAction) {
        sequence.addAction(sprite.actionFactory.createBroadcastAction(broadcastMessage, true))
    }
}
