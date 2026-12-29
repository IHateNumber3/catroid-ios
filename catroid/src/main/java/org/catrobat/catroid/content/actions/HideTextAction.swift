import Foundation

open class HideTextAction: TemporalAction {
    var variableToHide: UserVariable!
    var sprite: Sprite!
    var androidStringProvider: AndroidStringProvider!

    public required init() { super.init() }

    open override func begin() {
        if let variable = variableToHide, let sprite = sprite {
            // Keep the variable's dedicated text actor and its position/style.
            // Hiding is a visibility-state toggle; a later Show Variable turns it back on.
            ShowTextActor.setVariableVisibility(named: variable.name, sprite: sprite, visible: false)
        }
    }

    open override func update(_ percent: Float) { }
    public func setVariableToHide(_ variable: UserVariable) { variableToHide = variable }
    public func setSprite(_ sprite: Sprite) { self.sprite = sprite }
    public func setAndroidStringProvider(_ provider: AndroidStringProvider) { androidStringProvider = provider }
}
