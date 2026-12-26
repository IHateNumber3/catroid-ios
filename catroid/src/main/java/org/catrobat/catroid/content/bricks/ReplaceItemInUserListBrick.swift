import Foundation

open class ReplaceItemInUserListBrick: FormulaBrick {
    public required init() {
        super.init()
        addAllowedBrickField(.replaceItemInUserlistValue)
        addAllowedBrickField(.replaceItemInUserlistIndex)
    }
    public convenience init(_ value: String, _ index: Double) {
        self.init()
        setFormulaWithBrickField(.replaceItemInUserlistValue, Formula(value))
        setFormulaWithBrickField(.replaceItemInUserlistIndex, Formula(index))
    }
    open override func addActionToSequence(sprite: Sprite, sequence: ScriptSequenceAction) {
        sequence.addAction(sprite.actionFactory.createReplaceItemInUserListAction(sprite, sequence, getFormulaWithBrickField(.replaceItemInUserlistIndex), getFormulaWithBrickField(.replaceItemInUserlistValue), AddItemToUserListBrick.firstList(for: sprite)))
    }
}
