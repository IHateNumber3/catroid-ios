import Foundation

open class ShowTextColorSizeAlignmentAction: TemporalAction {
    public static let TAG: String = String(describing: ShowTextColorSizeAlignmentAction.self)
    var xPosition: Formula!
    var yPosition: Formula!
    var relativeTextSize: Formula!
    var color: Formula!
    var variableToShow: UserVariable!
    var scope: Scope!
    var alignment: Int = 0
    var showTextActor: ShowTextActor!
    var androidStringProvider: AndroidStringProvider!

    public required init() { super.init() }

    open override func begin() {
        do {
            let x = try xPosition.interpretInteger(scope)
            let y = try yPosition.interpretInteger(scope)
            let size = try relativeTextSize.interpretFloat(scope) / 100
            let resolvedColor = try color.interpretString(scope)
            let scene = StageListener.shared.stage

            if size <= 0 {
                // Zero size is the off state. Preserve the dedicated actor so its
                // position and style survive until the next Show Variable action.
                ShowTextActor.setVariableVisibility(named: variableToShow.name, sprite: scope.sprite, visible: false)
                showTextActor = scene.textNodes.compactMap { $0 as? ShowTextActor }.first(where: {
                    $0.variableNameToCompare == variableToShow.name && $0.associatedSprite === scope.sprite
                })
                actor = nil
                return
            }

            ShowTextActor.setVariableVisibility(named: variableToShow.name, sprite: scope.sprite, visible: true)
            if let existing = scene.textNodes.compactMap({ $0 as? ShowTextActor }).first(where: {
                $0.variableNameToCompare == variableToShow.name && $0.associatedSprite === scope.sprite
            }) {
                existing.updateDisplay(xPosition: x, yPosition: y, relativeSize: size,
                                       color: resolvedColor, alignment: alignment)
                showTextActor = existing
            } else {
                let newActor = ShowTextActor(userVariable: variableToShow,
                                             xPosition: x, yPosition: y,
                                             relativeSize: size, color: resolvedColor,
                                             sprite: scope.sprite, alignment: alignment,
                                             androidStringProvider: androidStringProvider)
                showTextActor = newActor
                scene.addActor(newActor)
            }
            actor = nil
        } catch {
            Log.d(ShowTextColorSizeAlignmentAction.TAG, "Could not show variable text", error)
        }
    }

    open override func update(_ percent: Float) {
        do {
            let x = try xPosition.interpretInteger(scope)
            let y = try yPosition.interpretInteger(scope)
            showTextActor?.setPositionX(x)
            showTextActor?.setPositionY(y)
            showTextActor?.updateVariables()
        } catch {
            Log.d(ShowTextColorSizeAlignmentAction.TAG, "Could not update variable text", error)
        }
    }

    public func setPosition(_ xPosition: Formula, _ yPosition: Formula) {
        self.xPosition = xPosition
        self.yPosition = yPosition
    }

    public func setRelativeTextSize(_ relativeTextSize: Formula) {
        self.relativeTextSize = relativeTextSize
    }

    public func setColor(_ color: Formula) {
        self.color = color
    }

    public func setScope(_ scope: Scope) {
        self.scope = scope
    }

    public func setVariableToShow(_ userVariable: UserVariable) {
        self.variableToShow = userVariable
    }

    public func setAlignment(_ alignment: Int) {
        self.alignment = alignment
    }

    public func setAndroidStringProvider(_ androidStringProvider: AndroidStringProvider) {
        self.androidStringProvider = androidStringProvider
    }
}
