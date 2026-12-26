import Foundation

/// Smoothly moves the current sprite to a coordinate over a duration in seconds.
open class GlideToBrick: FormulaBrick {
    public required init() {
        super.init()
        addAllowedBrickField(.xDestination)
        addAllowedBrickField(.yDestination)
        addAllowedBrickField(.durationInSeconds)
    }

    public convenience init(_ x: Formula, _ y: Formula, _ duration: Formula) {
        self.init()
        setFormulaWithBrickField(.xDestination, x)
        setFormulaWithBrickField(.yDestination, y)
        setFormulaWithBrickField(.durationInSeconds, duration)
    }

    open override var defaultBrickField: BrickField { .durationInSeconds }

    open override func addActionToSequence(sprite: Sprite, sequence: ScriptSequenceAction) {
        sequence.addAction(sprite.actionFactory.createGlideToAction(
            sprite, sequence,
            getFormulaWithBrickField(.xDestination),
            getFormulaWithBrickField(.yDestination),
            getFormulaWithBrickField(.durationInSeconds)
        ))
    }
}
