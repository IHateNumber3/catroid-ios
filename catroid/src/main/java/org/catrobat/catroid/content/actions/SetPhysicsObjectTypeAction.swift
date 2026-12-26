import Foundation

open class SetPhysicsObjectTypeAction: TemporalAction {
    private weak var physicsLook: PhysicsLook?
    var type: PhysicsObject.PhysicsType = .none

    public required init() { super.init() }

    open override func update(_ percent: Float) {
        physicsLook?.setPhysicsObjectType(type)
    }

    public func setPhysicsLook(_ physicsLook: PhysicsLook) {
        self.physicsLook = physicsLook
    }

    public func setType(_ type: PhysicsObject.PhysicsType) {
        self.type = type
    }
}
