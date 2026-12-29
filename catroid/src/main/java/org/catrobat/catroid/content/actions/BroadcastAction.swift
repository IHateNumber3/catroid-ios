import Foundation

/// Sends a named broadcast event to every active sprite, including clones.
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
        projectSprites = ProjectManager.shared.currentProject?.getSpriteListWithClones() ?? []
        super.initialize()
    }
}
