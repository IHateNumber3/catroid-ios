import Foundation

/// Instantly places the current sprite at the given coordinates.
open class PlaceAtBrick: FormulaBrick {
    public required init() {
        super.init()
        addAllowedBrickField(.xPosition)
        addAllowedBrickField(.yPosition)
    }

    public convenience init(_ x: Formula, _ y: Formula) {
        self.init()
        setFormulaWithBrickField(.xPosition, x)
        setFormulaWithBrickField(.yPosition, y)
    }

    open override var defaultBrickField: BrickField { .xPosition }

    open override func addActionToSequence(sprite: Sprite, sequence: ScriptSequenceAction) {
        sequence.addAction(sprite.actionFactory.createPlaceAtAction(
            sprite, sequence,
            getFormulaWithBrickField(.xPosition),
            getFormulaWithBrickField(.yPosition)
        ))
    }
}
