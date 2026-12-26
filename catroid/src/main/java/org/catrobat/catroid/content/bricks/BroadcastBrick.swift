import Foundation

/// Broadcasts a message to every sprite in the current project.
open class BroadcastBrick: BrickBaseType {
    public var broadcastMessage: String

    public required init() {
        broadcastMessage = ""
        super.init()
    }

    public init(_ message: String) {
        broadcastMessage = message
        super.init()
    }

    open override func copyState(from other: BrickBaseType) {
        super.copyState(from: other)
        if let other = other as? BroadcastBrick {
            broadcastMessage = other.broadcastMessage
        }
    }

    open override func addActionToSequence(sprite: Sprite, sequence: ScriptSequenceAction) {
        sequence.addAction(sprite.actionFactory.createBroadcastAction(broadcastMessage, false))
    }
}
