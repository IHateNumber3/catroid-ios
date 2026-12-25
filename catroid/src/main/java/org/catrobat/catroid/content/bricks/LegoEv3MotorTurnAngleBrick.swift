import Foundation

/// Native Catrobat EV3 motor turn-angle brick.
open class LegoEv3MotorTurnAngleBrick: FormulaBrick {
    public enum Motor: String, CaseIterable {
        case MOTOR_A
        case MOTOR_B
        case MOTOR_C
        case MOTOR_D
        case MOTOR_B_C
        case MOTOR_ALL
    }

    public var motor: Motor = .MOTOR_A

    public required init() {
        super.init()
        addAllowedBrickField(.legoEv3Degrees)
    }

    public convenience init(_ motor: Motor, _ degrees: Formula) {
        self.init()
        self.motor = motor
        setFormulaWithBrickField(.legoEv3Degrees, degrees)
    }

    open override func addRequiredResources(_ resourcesSet: ResourcesSet) {
        resourcesSet.add(.bluetoothLegoEv3)
        super.addRequiredResources(resourcesSet)
    }

    open override func addActionToSequence(sprite: Sprite, sequence: ScriptSequenceAction) {
        sequence.addAction(sprite.actionFactory.createLegoEv3MotorTurnAngleAction(
            sprite, sequence, motor, getFormulaWithBrickField(.legoEv3Degrees)
        ))
    }

    open override func copyState(from other: BrickBaseType) {
        super.copyState(from: other)
        if let other = other as? LegoEv3MotorTurnAngleBrick {
            motor = other.motor
        }
    }
}
