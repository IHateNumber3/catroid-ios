import Foundation

open class InsertItemIntoUserListBrick: FormulaBrick {
    public required init() {
        super.init()
        addAllowedBrickField(.insertItemIntoUserlistValue)
        addAllowedBrickField(.insertItemIntoUserlistIndex)
    }
    public convenience init(_ value: String, _ index: Double) {
        self.init()
        setFormulaWithBrickField(.insertItemIntoUserlistValue, Formula(value))
        setFormulaWithBrickField(.insertItemIntoUserlistIndex, Formula(index))
    }
    open override func addActionToSequence(sprite: Sprite, sequence: ScriptSequenceAction) {
        sequence.addAction(sprite.actionFactory.createInsertItemIntoUserListAction(sprite, sequence, getFormulaWithBrickField(.insertItemIntoUserlistIndex), getFormulaWithBrickField(.insertItemIntoUserlistValue), AddItemToUserListBrick.firstList(for: sprite)))
    }
}
