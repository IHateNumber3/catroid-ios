import Foundation

/// Sends a named broadcast event only to sprites in the currently playing scene.
open class BroadcastAction: EventAction {
    public var broadcastMessage: String?
    private var projectSprites: [Sprite] = []

    public override var receivingSprites: [Sprite] { projectSprites }

    public func setBroadcastMessage(_ message: String?) {
        broadcastMessage = message
    }

    public func setWait(_ wait: Bool) {
        self.wait = wait
    }

    public override func getEventId() -> EventId? {
        guard let broadcastMessage else { return nil }
        return BroadcastEventId(message: broadcastMessage)
    }

    open override func initialize() {
        projectSprites = ProjectManager.shared.currentlyPlayingScene?.spriteList ?? []
        super.initialize()
    }
}
