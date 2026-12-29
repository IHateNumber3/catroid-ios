import SpriteKit
import Foundation

public class StageScene: SKScene {
    
    public static let tag = "StageScene"
    
    // Флаги состояния (аналоги из Java)
    public var isPausedState: Bool = true
    public var isFinished: Bool = false
    public var firstFrameDrawn: Bool = false
    
    // Виртуальные размеры сцены (аналоги virtualWidth / virtualHeight)
    public var virtualWidth: CGFloat = 800.0
    public var virtualHeight: CGFloat = 480.0
    
    // Список спрайтов на сцене
    private var sprites: [Sprite] = []
    public var spritesFromStage: [Sprite] { sprites }
    private var bubbleActors: [ObjectIdentifier: ShowBubbleActor] = [:]
    public private(set) var actors: [Actor] = []
    public private(set) var textNodes: [SKNode] = []

    public func addActor(_ actor: Actor) {
        if !actors.contains(where: { $0 === actor }) { actors.append(actor) }

        // TextActor owns an SKLabelNode rather than being an SKNode itself.
        // Registering the Actor without attaching its label silently leaves
        // Set Text bricks invisible (including when executed inside loops).
        if let look = actor as? Look {
            if look.node.parent !== self { addChild(look.node) }
        } else if let textActor = actor as? TextActor {
            // Keep Set Text in the scene actor lifecycle and render its label
            // above sprite artwork, matching the Android Stage.addActor behavior.
            textActor.node.zPosition = 10_000
            if textActor.node.parent !== self { addChild(textActor.node) }
        }
    }

    public func addActor(_ node: SKNode) {
        if !textNodes.contains(where: { $0 === node }) { textNodes.append(node) }
        if node.parent !== self { addChild(node) }
    }

    public func removeTextNode(_ node: SKNode) {
        textNodes.removeAll { $0 === node }
        node.removeFromParent()
    }

    // MARK: - Bubble and clone compatibility APIs

    public func getBubbleActorForSprite(_ sprite: Sprite) -> ShowBubbleActor? {
        bubbleActors[ObjectIdentifier(sprite)]
    }

    public func setBubbleActorForSprite(_ sprite: Sprite, showBubbleActor bubble: ShowBubbleActor) {
        let key = ObjectIdentifier(sprite)
        if let previous = bubbleActors[key], previous !== bubble {
            previous.removeFromParent()
        }
        bubbleActors[key] = bubble
        if bubble.parent !== self { addChild(bubble) }
    }

    public func removeBubbleActorForSprite(_ sprite: Sprite) {
        guard let bubble = bubbleActors.removeValue(forKey: ObjectIdentifier(sprite)) else { return }
        bubble.close()
    }

    @discardableResult
    public func removeClonedSpriteFromStage(_ sprite: Sprite) -> Bool {
        guard sprite.isClone,
              let index = sprites.firstIndex(where: { $0 === sprite }) else { return false }
        removeBubbleActorForSprite(sprite)
        sprite.releaseAllPointers()
        if let look = sprite.look {
            actors.removeAll { ($0 as? Look) === look }
            look.node.removeFromParent()
        }
        sprites.remove(at: index)
        sprite.invalidate()
        return true
    }

    public func registerSprite(_ sprite: Sprite) {
        if !sprites.contains(where: { $0 === sprite }) { sprites.append(sprite) }
    }

    /// Releases a synthetic touch pointer used by translated Pocket Code actions.
    public func touchUp(x: Int, y: Int, pointer: Int, button: Int) {
        TouchUtil.touchUp(pointer: pointer)
    }
    
    override public func didMove(to view: SKView) {
        super.didMove(to: view)
        
        print("[\(StageScene.tag)] Stage scene created and moved to view.")
        
        // Инициализация размеров, камеры и физического мира
        setupVirtualScreen()
        loadSceneContent()
    }
    
    private func setupVirtualScreen() {
        // Catrobat coordinates are centered: (0, 0) is the center of the virtual stage.
        // SpriteKit's default scene anchor is the bottom-left, so explicitly move the
        // scene origin to its center. This must be identical on every scene reload.
        anchorPoint = CGPoint(x: 0.5, y: 0.5)
        scaleMode = .aspectFit
    }
    
    private func loadSceneContent() {
        print("[\(StageScene.tag)] Loading sprites and actors...")
        guard let scene = ProjectManager.shared.currentlyPlayingScene else {
            isPausedState = false
            firstFrameDrawn = true
            return
        }
        loadScene(scene)
        isPausedState = false
        firstFrameDrawn = true
    }

    /// Rebuilds the visible actor layer for the selected Catrobat scene.
    public func loadScene(_ scene: Scene, freshStart: Bool = false) {
        // Detach every actor owned by the outgoing scene before replacing sprite looks.
        for sprite in sprites { sprite.look.node.removeFromParent() }
        for textActor in actors.compactMap({ $0 as? TextActor }) {
            textActor.node.removeFromParent()
        }
        for node in textNodes { node.removeFromParent() }
        textNodes.removeAll()
        for bubble in bubbleActors.values { bubble.close() }
        bubbleActors.removeAll()
        actors.removeAll { $0 is Look || $0 is TextActor }

        if freshStart {
            // Android StageListener.create() resets the physics world and each sprite
            // before constructing a fresh scene. Set current scene before this call so
            // PhysicsLook instances bind to the correct world's bodies.
            _ = scene.resetPhysicsWorld()
            scene.firstStart = true
            for sprite in scene.spriteList { sprite.resetSprite() }
        }

        sprites = scene.spriteList
        for sprite in sprites {
            if sprite.look.lookData == nil, let firstLook = sprite.lookList.first { sprite.look.setLookData(firstLook) }
            addActor(sprite.look)
            sprite.initConditionScriptTriggers()
            sprite.initIfConditionBrickTriggers()
            sprite.initializeEventThreads(startType: .start)
        }
        isFinished = false
        cameraPositionerResetIfAvailable()
    }

    private func cameraPositionerResetIfAvailable() {
        StageListener.shared.cameraPositioner.reset()
    }
    
    // MARK: - Touch input (SpriteKit → Catrobat actor coordinates)
    private var touchPointers: [ObjectIdentifier: Int] = [:]
    private var nextTouchPointer = 0

    override public func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesBegan(touches, with: event)
        guard !isPausedState, !isFinished else { return }
        for touch in touches {
            let pointer = nextTouchPointer
            nextTouchPointer += 1
            touchPointers[ObjectIdentifier(touch)] = pointer
            let point = touch.location(in: self)
            let x = Float(point.x)
            let y = Float(point.y)

            // The Android stage dispatches an object tap only to the topmost
            // opaque pixel. Transparent pixels fall through to lower sprites.
            var handledBySprite = false
            for look in actors.reversed().compactMap({ $0 as? Look }) {
                guard look.hit(x: x, y: y, touchable: true) != nil else { continue }
                if look.doTouchDown(stageX: x, stageY: y, pointer: pointer) {
                    handledBySprite = true
                    break
                }
            }
            TouchUtil.touchDown(x: x, y: y, pointer: pointer,
                                fireBackgroundEvent: !handledBySprite)
        }
    }

    override public func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesMoved(touches, with: event)
        for touch in touches {
            guard let pointer = touchPointers[ObjectIdentifier(touch)] else { continue }
            let point = touch.location(in: self)
            TouchUtil.updatePosition(x: Float(point.x), y: Float(point.y), pointer: pointer)
        }
    }

    override public func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesEnded(touches, with: event)
        releaseTouches(touches)
    }

    override public func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesCancelled(touches, with: event)
        releaseTouches(touches)
    }

    private func releaseTouches(_ touches: Set<UITouch>) {
        for touch in touches {
            guard let pointer = touchPointers.removeValue(forKey: ObjectIdentifier(touch)) else { continue }
            TouchUtil.touchUp(pointer: pointer)
        }
    }

    // MARK: - Game loop (iOS equivalent of scene2d Stage.act)
    private var previousFrameTime: TimeInterval = 0
    override public func update(_ currentTime: TimeInterval) {
        super.update(currentTime)
        guard !isFinished, !isPausedState else { previousFrameTime = currentTime; return }
        let rawDelta = previousFrameTime > 0 ? currentTime - previousFrameTime : 1.0 / 60.0
        previousFrameTime = currentTime
        let delta = Float(min(max(rawDelta, 0), 0.1))
        for actor in actors { actor.act(delta) }
        // "Show variable" actors persist after their brick has run. Refresh their
        // labels every frame so Set/Change Variable bricks are reflected immediately.
        for node in textNodes {
            (node as? ShowTextActor)?.updateVariables()
        }
        StageListener.shared.cameraPositioner.updateCameraPositionForFocusedSprite()
    }
    
    // MARK: - Управление состоянием (Pause / Resume / Finish)
    
    public func pauseScene() {
        isPausedState = true
        print("[\(StageScene.tag)] Scene paused.")
    }
    
    public func resumeScene() {
        isPausedState = false
        print("[\(StageScene.tag)] Scene resumed.")
    }
    
    public func finishScene() {
        isFinished = true
        print("[\(StageScene.tag)] Scene finished.")
    }
    
    // MARK: - Работа со спрайтами и клонами
    
    private static var nextCloneIdentifier: UInt64 = 0

    @discardableResult
    public func cloneSprite(_ cloneMe: Sprite) -> Sprite? {
        guard sprites.contains(where: { $0 === cloneMe }),
              let sourceLookData = cloneMe.look?.lookData else { return nil }

        Self.nextCloneIdentifier &+= 1
        let clone = Sprite(name: "\(cloneMe.name)-c\(Self.nextCloneIdentifier)")
        clone.isClone = true
        clone.myOriginal = cloneMe.isClone ? (cloneMe.myOriginal ?? cloneMe) : cloneMe
        clone.actionFactory = cloneMe.actionFactory
        clone.lookList = cloneMe.lookList.map { $0.clone() }
        clone.soundList = cloneMe.soundList
        clone.nfcTagList = cloneMe.nfcTagList.map { $0.clone() }
        clone.userVariables = cloneMe.getUserVariablesCopy()
        clone.userLists = cloneMe.getUserListsCopy()
        clone.userDefinedBrickList = cloneMe.userDefinedBrickList.compactMap { $0.clone() }
        clone.scriptList = cloneMe.scriptList.map { $0.clone() }

        clone.look = Look(sprite: clone)
        if let index = cloneMe.lookList.firstIndex(where: { $0 === sourceLookData }),
           clone.lookList.indices.contains(index) {
            clone.look.setLookData(clone.lookList[index])
        } else if let first = clone.lookList.first {
            clone.look.setLookData(first)
        }
        cloneMe.look.copyTo(clone.look)
        clone.penConfiguration = cloneMe.penConfiguration
        clone.plot = cloneMe.plot
        clone.runningStitch = cloneMe.runningStitch

        registerSprite(clone)
        addActor(clone.look)
        clone.initConditionScriptTriggers()
        clone.initIfConditionBrickTriggers()
        clone.initializeEventThreads(startType: .startAsClone)
        return clone
    }

    public func removeClonedSprite(_ sprite: Sprite) -> Bool {
        return removeClonedSpriteFromStage(sprite)
    }
}
