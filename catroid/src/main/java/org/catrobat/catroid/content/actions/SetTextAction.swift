import Foundation

open class SetTextAction: TemporalAction {
    var endX: Formula!
    var endY: Formula!
    var text: Formula!
    var scope: Scope!
    private var textActor: TextActor?

    public required init() { super.init() }

    open override func begin() {
        do {
            let string = try text.interpretString(scope)
            let posX = try endX.interpretInteger(scope)
            let posY = try endY.interpretInteger(scope)

            // A loop can execute this same SetText brick thousands of times.
            // Reuse its actor instead of adding a new permanent label on every pass.
            if textActor == nil {
                textActor = TextActor(text: string, posX: posX, posY: posY)
            } else {
                textActor?.setText(string)
                textActor?.setPosX(posX)
                textActor?.setPosY(posY)
            }
            if let textActor {
                StageListener.shared.addActor(textActor)
            }
        } catch let exception {
            Log.e(String(describing: type(of: self)), String(describing: exception))
        }
    }

    open override func update(_ percent: Float) {
        do {
            guard let textActor else { return }
            let str = try text.interpretString(scope)
            let posX = try endX.interpretInteger(scope)
            let posY = try endY.interpretInteger(scope)
            textActor.setText(str)
            textActor.setPosX(posX)
            textActor.setPosY(posY)
        } catch let exception {
            Log.e(String(describing: type(of: self)), String(describing: exception))
        }
    }

    public func setPosition(_ x: Formula, _ y: Formula) {
        endX = x
        endY = y
    }

    public func setText(_ text: Formula) {
        self.text = text
    }

    public func setScope(_ scope: Scope) {
        self.scope = scope
    }
}
