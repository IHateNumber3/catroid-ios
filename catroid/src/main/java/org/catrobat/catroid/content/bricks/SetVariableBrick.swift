import Foundation

/// Assigns a formula result to the selected object's first variable.
/// The variable itself remains managed by the object's Variables panel.
open class SetVariableBrick: FormulaBrick {
    public required init() {
        super.init()
        addAllowedBrickField(.variable)
    }

    public convenience init(_ value: Double) {
        self.init()
        setFormulaWithBrickField(.variable, Formula(value))
    }

    open override func addActionToSequence(sprite: Sprite, sequence: ScriptSequenceAction) {
        let selectedName = getFormulaWithBrickField(.variable).root?.getValue()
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
        sequence.addAction(sprite.actionFactory.createSetVariableAction(sprite, sequence, getFormulaWithBrickField(.variable), variable))
    }
}
