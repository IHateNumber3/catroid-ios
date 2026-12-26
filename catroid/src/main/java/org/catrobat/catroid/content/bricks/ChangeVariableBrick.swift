import Foundation

/// Adds a formula result to the selected object's first variable.
open class ChangeVariableBrick: FormulaBrick {
    public required init() {
        super.init()
        addAllowedBrickField(.variableChange)
    }

    public convenience init(_ value: Double) {
        self.init()
        setFormulaWithBrickField(.variableChange, Formula(value))
    }

    open override func addActionToSequence(sprite: Sprite, sequence: ScriptSequenceAction) {
        let selectedName = getFormulaWithBrickField(.variableChange).root?.getValue()
        let project = ProjectManager.shared.currentProject
        let allVariables = sprite.userVariables + (project?.userVariables ?? []) + (project?.multiplayerVariables ?? [])
        let variable: UserVariable
        if let selected = allVariables.first(where: { $0.name == selectedName }) {
            variable = selected
        } else if let existing = sprite.userVariables.first {
            variable = existing
        } else {
            variable = UserVariable(name: "Переменная")
            sprite.userVariables.append(variable)
        }
        sequence.addAction(sprite.actionFactory.createChangeVariableAction(sprite, sequence, getFormulaWithBrickField(.variableChange), variable))
    }
}
