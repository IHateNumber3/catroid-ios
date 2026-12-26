import Foundation

/// Catroid physics body type selector.
open class SetPhysicsObjectTypeBrick: BrickBaseType {
    public var physicsType: PhysicsObject.PhysicsType = .none

    public required init() { super.init() }

    public convenience init(_ type: PhysicsObject.PhysicsType) {
        self.init()
        physicsType = type
    }

    open override func addRequiredResources(_ resourcesSet: ResourcesSet) {
        resourcesSet.add(.physics)
    }

    open override func addActionToSequence(sprite: Sprite, sequence: ScriptSequenceAction) {
        let action = SetPhysicsObjectTypeAction()
        if let physicsLook = sprite.look as? PhysicsLook {
            action.setPhysicsLook(physicsLook)
            action.setType(physicsType)
            sequence.addAction(action)
        }
    }
}
