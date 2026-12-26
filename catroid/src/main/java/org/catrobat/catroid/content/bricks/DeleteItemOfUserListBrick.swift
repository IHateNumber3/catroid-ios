import Foundation

open class DeleteItemOfUserListBrick: FormulaBrick {
    public required init() { super.init(); addAllowedBrickField(.listDeleteItem) }
    public convenience init(_ index: Double) { self.init(); setFormulaWithBrickField(.listDeleteItem, Formula(index)) }
    open override func addActionToSequence(sprite: Sprite, sequence: ScriptSequenceAction) {
        sequence.addAction(sprite.actionFactory.createDeleteItemOfUserListAction(sprite, sequence, getFormulaWithBrickField(.listDeleteItem), AddItemToUserListBrick.firstList(for: sprite)))
    }
}
