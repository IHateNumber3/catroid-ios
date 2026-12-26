import Foundation

/// Assigns a formula result to the selected variable.
open class SetVariableBrick: UserVariableBrickWithFormula {
    public required init() {
        super.init()
        addAllowedBrickField(.variable)
    }

    public convenience init(_ value: Double) {
        self.init()
        setFormulaWithBrickField(.variable, Formula(value))
    }

    open override func addActionToSequence(sprite: Sprite, sequence: ScriptSequenceAction) {
        let variable: UserVariable
        if let selected = userVariable {
            variable = selected
        } else if let existing = sprite.userVariables.first {
            variable = existing
            userVariable = existing
        } else {
            variable = UserVariable(name: "Переменная")
            sprite.addUserVariable(variable)
            userVariable = variable
        }
        sequence.addAction(sprite.actionFactory.createSetVariableAction(sprite, sequence, getFormulaWithBrickField(.variable), variable))
    }
}
