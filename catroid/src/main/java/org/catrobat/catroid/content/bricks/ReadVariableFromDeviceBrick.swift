import Foundation

/// Loads the selected object's first variable from persistent device storage.
open class ReadVariableFromDeviceBrick: BrickBaseType {
    public required init() { super.init() }

    open override func addActionToSequence(sprite: Sprite, sequence: ScriptSequenceAction) {
        let variable: UserVariable
        if let existing = sprite.userVariables.first {
            variable = existing
        } else {
            variable = UserVariable(name: "Переменная")
            sprite.userVariables.append(variable)
        }
        sequence.addAction(sprite.actionFactory.createReadVariableFromDeviceAction(variable))
    }
}
