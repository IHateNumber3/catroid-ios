import UIKit
import UniformTypeIdentifiers
import CoreFoundation
import CoreImage
import ZIPFoundation

/// Pocket Paint-style editor for Catroid looks. The returned composite keeps alpha.
public final class SpriteDrawingViewController: UIViewController, UIScrollViewDelegate, UIDocumentPickerDelegate, UIColorPickerViewControllerDelegate {
    private enum Tool: String, CaseIterable {
        case brush = "Кисть", eraser = "Ластик", line = "Линия"
        case rectangle = "Прямоугольник", ellipse = "Эллипс"
        case star = "Звезда", heart = "Сердце", roundedRectangle = "Скруглённый прямоугольник", hexagon = "Шестиугольник", polygon = "Многоугольник"
        case fill = "Заливка", pipette = "Пипетка", text = "Текст"
        case linearGradient = "Линейный градиент", radialGradient = "Радиальный градиент"
        case hand = "Перемещение", cursor = "Курсор", spray = "Распылитель", watercolor = "Акварель"
        case smudge = "Размазывание", clip = "Выделение", crop = "Обрезка", stamp = "Штамп"

        var icon: String {
            switch self {
            case .brush: return "paintbrush.pointed"
            case .eraser: return "eraser"
            case .line: return "line.diagonal"
            case .rectangle: return "rectangle"
            case .ellipse: return "circle"
            case .star: return "star"
            case .heart: return "heart.fill"
            case .roundedRectangle: return "rectangle.roundedtop"
            case .hexagon: return "hexagon"
            case .polygon: return "pentagon"
            case .fill: return "drop.fill"
            case .linearGradient: return "paintbrush.pointed.fill"
            case .radialGradient: return "circle.dotted"
            case .pipette: return "eyedropper"
            case .text: return "textformat"
            case .hand: return "hand.draw"
            case .cursor: return "cursorarrow"
            case .spray: return "spraycan"
            case .watercolor: return "drop"
            case .smudge: return "scribble.variable"
            case .clip: return "selection.pin.in.out"
            case .crop: return "crop"
            case .stamp: return "photo.badge.plus"
            }
        }
    }

    private enum LayerBlend: String, CaseIterable {
        case normal = "Обычный", multiply = "Умножение", screen = "Экран"
        case overlay = "Перекрытие", darken = "Затемнение", lighten = "Осветление"
        var cgMode: CGBlendMode {
            switch self {
            case .normal: return .normal
            case .multiply: return .multiply
            case .screen: return .screen
            case .overlay: return .overlay
            case .darken: return .darken
            case .lighten: return .lighten
            }
        }
    }
    private struct Snapshot {
        let layers: [UIImage]
        let opacities: [CGFloat]
        let visibility: [Bool]
        let names: [String]
        let locks: [Bool]
        let blendModes: [LayerBlend]
        let active: Int
        let canvasSize: CGSize
        let selection: CGRect?
    }

    private let completion: (UIImage) -> Void
    private var canvasSize: CGSize
    private var layers: [UIImage]
    private var layerOpacities: [CGFloat] = [1]
    private var layerVisibility: [Bool] = [true]
    private var layerNames: [String] = ["Фон"]
    private var layerLocked: [Bool] = [false]
    private var layerBlendModes: [LayerBlend] = [.normal]
    private var activeLayer = 0
    private var tool: Tool = .brush
    private var color: UIColor = .black
    private var secondaryColor: UIColor = .systemBlue
    private var polygonSides = 5
    private var dashedShapes = false
    private var width: CGFloat = 8
    private var brushOpacity: CGFloat = 1
    private var fillTolerance: Int = 18
    private var boldText = false
    private var outlinedText = false
    private var shadowedText = false
    private var textAlignment: NSTextAlignment = .left
    private var filledShapes = false
    private var squareBrushTip = false
    private var undo: [Snapshot] = []
    private var redo: [Snapshot] = []
    private var strokePoint: CGPoint?
    private var cursorPosition: CGPoint?
    private var cursorDrawingActive = false
    private var cursorGestureMoved = false
    private var cursorGestureStart: CGPoint?
    private var selectionStart: CGPoint?
    private var selectionEnd: CGPoint?
    private var selectedRect: CGRect?
    private var clipboardImage: UIImage?
    private var changed = false

    private let scroll = UIScrollView()
    private let canvas = PocketPaintCanvasView()
    private let tools = UIStackView()
    private let slider = UISlider()
    private let widthLabel = UILabel()
    private let status = UILabel()
    private let colorWell = UIColorWell()
    private let layerButton = UIButton(type: .system)
    private let transformButton = UIButton(type: .system)

    public init(initialImage: UIImage? = nil, completion: @escaping (UIImage) -> Void) {
        self.completion = completion
        if let image = initialImage {
            let size = CGSize(width: max(1.0, image.size.width * image.scale),
                              height: max(1.0, image.size.height * image.scale))
            self.canvasSize = CGSize(width: min(4096.0, size.width), height: min(4096.0, size.height))
            self.layers = [Self.normalized(image, to: self.canvasSize)]
        } else {
            let project = ProjectManager.shared.currentProject
            self.canvasSize = CGSize(
                width: min(4096.0, max(1.0, CGFloat(project?.xmlHeader.virtualScreenWidth ?? 480))),
                height: min(4096.0, max(1.0, CGFloat(project?.xmlHeader.virtualScreenHeight ?? 360)))
            )
            self.layers = [Self.transparent(self.canvasSize)]
        }
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { return nil }

    public override func viewDidLoad() {
        super.viewDidLoad()
        CatroidMaterial3.apply(to: self, title: "Рисование")
        navigationItem.leftBarButtonItem = UIBarButtonItem(title: "Отмена", style: .plain, target: self, action: #selector(cancel))
        navigationItem.rightBarButtonItems = [
            UIBarButtonItem(title: "Готово", style: .done, target: self, action: #selector(done)),
            UIBarButtonItem(image: UIImage(systemName: "square.and.arrow.up"), style: .plain, target: self, action: #selector(export))
        ]
        configureEditor()
        render()
    }

    public override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        fitCanvasIfNeeded()
    }

    private func configureEditor() {
        view.backgroundColor = CatroidMaterial3.background
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.delegate = self
        scroll.minimumZoomScale = 0.05
        scroll.maximumZoomScale = 24
        scroll.bouncesZoom = true
        scroll.backgroundColor = CatroidMaterial3.surfaceContainer
        scroll.showsVerticalScrollIndicator = true
        scroll.showsHorizontalScrollIndicator = true
        view.addSubview(scroll)

        canvas.frame = CGRect(origin: .zero, size: canvasSize)
        canvas.onBegin = { [weak self] in self?.touchBegan($0) }
        canvas.onMove = { [weak self] in self?.touchMoved($0) }
        canvas.onEnd = { [weak self] in self?.touchEnded($0) }
        scroll.addSubview(canvas)

        let bottom = UIView()
        bottom.translatesAutoresizingMaskIntoConstraints = false
        bottom.backgroundColor = CatroidMaterial3.surface
        view.addSubview(bottom)

        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 7
        stack.translatesAutoresizingMaskIntoConstraints = false
        bottom.addSubview(stack)

        let actions = UIStackView()
        actions.axis = .horizontal
        actions.alignment = .center
        actions.distribution = .equalSpacing
        stack.addArrangedSubview(actions)

        let undoButton = makeButton("arrow.uturn.backward", title: nil, action: #selector(undoTapped))
        let redoButton = makeButton("arrow.uturn.forward", title: nil, action: #selector(redoTapped))
        layerButton.setImage(UIImage(systemName: "square.3.layers.3d"), for: .normal)
        layerButton.accessibilityLabel = "Слои"
        layerButton.addTarget(self, action: #selector(showLayers), for: .touchUpInside)
        let importButton = makeButton("photo.badge.plus", title: nil, action: #selector(importImage))
        transformButton.setImage(UIImage(systemName: "crop.rotate"), for: .normal)
        transformButton.accessibilityLabel = "Преобразование"
        transformButton.addTarget(self, action: #selector(showTransforms), for: .touchUpInside)
        colorWell.selectedColor = color
        colorWell.supportsAlpha = true
        colorWell.addTarget(self, action: #selector(colorChanged), for: .valueChanged)
        [undoButton, redoButton, layerButton, importButton, transformButton, colorWell].forEach(actions.addArrangedSubview)

        let widthRow = UIStackView()
        widthRow.axis = .horizontal
        widthRow.alignment = .center
        widthRow.spacing = 10
        stack.addArrangedSubview(widthRow)
        widthLabel.font = .systemFont(ofSize: 12, weight: .medium)
        widthLabel.textColor = CatroidMaterial3.onSurfaceVariant
        widthLabel.widthAnchor.constraint(equalToConstant: 62).isActive = true
        slider.minimumValue = 1
        slider.maximumValue = 120
        slider.value = Float(width)
        slider.addTarget(self, action: #selector(widthChanged), for: .valueChanged)
        widthRow.addArrangedSubview(widthLabel)
        widthRow.addArrangedSubview(slider)
        let tipButton = UIButton(type: .system)
        tipButton.setTitle("Круглая", for: .normal)
        tipButton.titleLabel?.font = .systemFont(ofSize: 11, weight: .medium)
        tipButton.addTarget(self, action: #selector(toggleBrushTip(_:)), for: .touchUpInside)
        widthRow.addArrangedSubview(tipButton)

        status.font = .systemFont(ofSize: 11)
        status.textAlignment = .center
        status.textColor = CatroidMaterial3.onSurfaceVariant
        stack.addArrangedSubview(status)

        let toolScroll = UIScrollView()
        toolScroll.showsHorizontalScrollIndicator = false
        stack.addArrangedSubview(toolScroll)
        toolScroll.heightAnchor.constraint(equalToConstant: 42).isActive = true
        tools.axis = .horizontal
        tools.spacing = 7
        tools.translatesAutoresizingMaskIntoConstraints = false
        toolScroll.addSubview(tools)
        NSLayoutConstraint.activate([
            tools.leadingAnchor.constraint(equalTo: toolScroll.contentLayoutGuide.leadingAnchor, constant: 2),
            tools.trailingAnchor.constraint(equalTo: toolScroll.contentLayoutGuide.trailingAnchor, constant: -2),
            tools.topAnchor.constraint(equalTo: toolScroll.contentLayoutGuide.topAnchor),
            tools.bottomAnchor.constraint(equalTo: toolScroll.contentLayoutGuide.bottomAnchor),
            tools.heightAnchor.constraint(equalTo: toolScroll.frameLayoutGuide.heightAnchor)
        ])
        for item in Tool.allCases {
            let button = UIButton(type: .system)
            button.tag = Tool.allCases.firstIndex(of: item) ?? 0
            button.setImage(UIImage(systemName: item.icon), for: .normal)
            button.setTitle(item.rawValue, for: .normal)
            button.titleLabel?.font = .systemFont(ofSize: 10, weight: .medium)
            button.tintColor = CatroidMaterial3.onSurface
            button.backgroundColor = CatroidMaterial3.surfaceContainer
            button.layer.cornerRadius = 9
            button.contentEdgeInsets = UIEdgeInsets(top: 6, left: 9, bottom: 6, right: 9)
            button.addTarget(self, action: #selector(toolTapped(_:)), for: .touchUpInside)
            tools.addArrangedSubview(button)
        }

        NSLayoutConstraint.activate([
            bottom.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            bottom.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            bottom.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
            bottom.heightAnchor.constraint(equalToConstant: 184),
            stack.leadingAnchor.constraint(equalTo: bottom.leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: bottom.trailingAnchor, constant: -12),
            stack.topAnchor.constraint(equalTo: bottom.topAnchor, constant: 7),
            stack.bottomAnchor.constraint(equalTo: bottom.bottomAnchor, constant: -7),
            scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: bottom.topAnchor)
        ])
    }

    private func makeButton(_ icon: String, title: String?, action: Selector) -> UIButton {
        let button = UIButton(type: .system)
        button.setImage(UIImage(systemName: icon), for: .normal)
        if let title { button.setTitle(title, for: .normal) }
        button.addTarget(self, action: action, for: .touchUpInside)
        return button
    }

    public func viewForZooming(in scrollView: UIScrollView) -> UIView? { canvas }

    private func fitCanvasIfNeeded() {
        guard scroll.bounds.width > 0, scroll.bounds.height > 0,
              scroll.contentSize == .zero || scroll.zoomScale == 1 else { return }
        let fit = max(0.05, min(scroll.bounds.width / canvasSize.width, scroll.bounds.height / canvasSize.height))
        scroll.minimumZoomScale = fit
        scroll.zoomScale = fit
        scroll.contentSize = canvasSize
    }

    private func resetZoom() {
        guard scroll.bounds.width > 0, scroll.bounds.height > 0 else { return }
        let fit = max(0.05, min(scroll.bounds.width / canvasSize.width, scroll.bounds.height / canvasSize.height))
        scroll.minimumZoomScale = fit
        scroll.zoomScale = fit
        scroll.contentSize = canvasSize
    }

    private static func transparent(_ size: CGSize) -> UIImage {
        let f = UIGraphicsImageRendererFormat()
        f.scale = 1
        f.opaque = false
        return UIGraphicsImageRenderer(size: size, format: f).image { _ in }
    }

    private static func normalized(_ image: UIImage, to size: CGSize) -> UIImage {
        let f = UIGraphicsImageRendererFormat()
        f.scale = 1
        f.opaque = false
        return UIGraphicsImageRenderer(size: size, format: f).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }

    private static func positioned(_ image: UIImage, on size: CGSize, x: Int, y: Int) -> UIImage {
        let f = UIGraphicsImageRendererFormat()
        f.scale = 1
        f.opaque = false
        return UIGraphicsImageRenderer(size: size, format: f).image { _ in
            image.draw(in: CGRect(x: x, y: y, width: image.size.width, height: image.size.height))
        }
    }

    private func composite() -> UIImage {
        let f = UIGraphicsImageRendererFormat()
        f.scale = 1
        f.opaque = false
        return UIGraphicsImageRenderer(size: canvasSize, format: f).image { _ in
            for index in layers.indices where layerVisibility.indices.contains(index) && layerVisibility[index] {
                layers[index].draw(in: CGRect(origin: .zero, size: canvasSize),
                                   blendMode: layerBlendModes.indices.contains(index) ? layerBlendModes[index].cgMode : .normal,
                                   alpha: layerOpacities.indices.contains(index) ? layerOpacities[index] : 1)
            }
        }
    }

    private func renderLayer(_ image: UIImage, _ draw: (CGContext) -> Void) -> UIImage {
        let f = UIGraphicsImageRendererFormat()
        f.scale = 1
        f.opaque = false
        return UIGraphicsImageRenderer(size: canvasSize, format: f).image { context in
            image.draw(in: CGRect(origin: .zero, size: canvasSize))
            draw(context.cgContext)
        }
    }

    private func snapshot() {
        undo.append(Snapshot(layers: layers, opacities: layerOpacities, visibility: layerVisibility, names: layerNames, locks: layerLocked, blendModes: layerBlendModes, active: activeLayer, canvasSize: canvasSize, selection: selectedRect))
        if undo.count > 24 { undo.removeFirst() }
        redo.removeAll()
        changed = true
    }

    private func render() {
        canvas.image = composite()
        canvas.previewStart = selectionStart
        canvas.previewEnd = selectionEnd
        canvas.previewColor = color
        canvas.previewWidth = width
        canvas.previewKind = [.line, .rectangle, .ellipse, .star, .heart, .roundedRectangle, .hexagon, .polygon, .linearGradient, .radialGradient, .clip, .crop].contains(tool) ? tool.rawValue : nil
        canvas.selectionRect = selectedRect
        canvas.cursorPosition = tool == .cursor ? cursorPosition : nil
        canvas.cursorActiveColor = cursorDrawingActive ? color : UIColor(white: 0.7, alpha: 1)
        canvas.cursorSquare = squareBrushTip
        canvas.previewDashed = dashedShapes
        canvas.setNeedsDisplay()
        widthLabel.text = "\(Int(width)) px"
        let activeName = layerNames.indices.contains(activeLayer) ? layerNames[activeLayer] : "Слой \(activeLayer + 1)"
        let lockMark = layerLocked.indices.contains(activeLayer) && layerLocked[activeLayer] ? " · 🔒" : ""
        let cursorState = tool == .cursor ? (cursorDrawingActive ? " · Рисование включено" : " · Нажмите для рисования") : ""
        status.text = "\(tool.rawValue)\(cursorState) · \(activeName) (\(activeLayer + 1)/\(layers.count))\(lockMark) · \(Int(canvasSize.width))×\(Int(canvasSize.height))"
        for (index, item) in tools.arrangedSubviews.enumerated() {
            guard let button = item as? UIButton else { continue }
            button.backgroundColor = Tool.allCases[index] == tool ? CatroidMaterial3.surfaceElevated : CatroidMaterial3.surfaceContainer
            button.tintColor = CatroidMaterial3.onSurface
        }
    }

    private func point(_ point: CGPoint) -> CGPoint {
        CGPoint(x: min(max(0.0, point.x), canvasSize.width - 1.0),
                y: min(max(0.0, point.y), canvasSize.height - 1.0))
    }

    private func touchBegan(_ raw: CGPoint) {
        let p = point(raw)
        if tool != .pipette, layerLocked.indices.contains(activeLayer), layerLocked[activeLayer] {
            status.text = "Слой заблокирован · снимите 🔒 для рисования"
            return
        }
        switch tool {
        case .cursor:
            cursorPosition = p
            cursorGestureStart = p
            cursorGestureMoved = false
            strokePoint = cursorDrawingActive ? p : nil
            if cursorDrawingActive { snapshot() }
            render()
        case .brush, .eraser, .spray, .watercolor, .smudge:
            snapshot()
            strokePoint = p
            stroke(from: p, to: p)
        case .line, .rectangle, .ellipse, .star, .heart, .roundedRectangle, .hexagon, .polygon, .linearGradient, .radialGradient, .clip, .crop:
            selectionStart = p
            selectionEnd = p
        case .fill:
            snapshot()
            floodFill(p)
            render()
        case .pipette:
            color = sample(p) ?? color
            colorWell.selectedColor = color
            tool = .brush
            render()
        case .text:
            addText(at: p)
        case .hand:
            snapshot()
            strokePoint = p
        case .stamp:
            break
        }
    }

    private func touchMoved(_ raw: CGPoint) {
        let p = point(raw)
        if tool == .cursor {
            cursorPosition = p
            if let start = cursorGestureStart, hypot(p.x - start.x, p.y - start.y) > 3 { cursorGestureMoved = true }
            if cursorDrawingActive, let previous = strokePoint {
                stroke(from: previous, to: p)
                strokePoint = p
            }
            render()
            return
        }
        if [.brush, .eraser, .spray, .watercolor, .smudge].contains(tool), let previous = strokePoint {
            stroke(from: previous, to: p)
            strokePoint = p
            render()
        } else if [.line, .rectangle, .ellipse, .star, .heart, .roundedRectangle, .hexagon, .polygon, .linearGradient, .radialGradient, .clip, .crop].contains(tool) {
            selectionEnd = p
            render()
        } else if tool == .hand, let previous = strokePoint {
            moveLayer(by: CGSize(width: p.x - previous.x, height: p.y - previous.y))
            strokePoint = p
            render()
        }
    }

    private func touchEnded(_ raw: CGPoint) {
        let p = point(raw)
        if tool == .cursor {
            cursorPosition = p
            if cursorDrawingActive {
                if cursorGestureMoved, let previous = strokePoint { stroke(from: previous, to: p) }
                else if !cursorGestureMoved { cursorDrawingActive = false }
            } else if !cursorGestureMoved {
                snapshot()
                stroke(from: p, to: p)
                cursorDrawingActive = true
            }
            strokePoint = nil
            cursorGestureStart = nil
            render()
            return
        }
        if [.brush, .eraser, .spray, .watercolor, .smudge].contains(tool) {
            if let previous = strokePoint { stroke(from: previous, to: p) }
        } else if let start = selectionStart {
            selectionEnd = p
            switch tool {
            case .line, .rectangle, .ellipse, .star, .heart, .roundedRectangle, .hexagon, .polygon:
                snapshot()
                drawShape(start, p)
            case .linearGradient, .radialGradient:
                snapshot()
                drawGradient(start, p, radial: tool == .radialGradient)
            case .clip:
                let rect = CGRect(x: min(start.x, p.x), y: min(start.y, p.y), width: abs(p.x - start.x), height: abs(p.y - start.y)).integral
                if rect.width > 1, rect.height > 1 { selectedRect = rect }
            case .crop:
                cropCanvas(start, p)
            default: break
            }
        }
        strokePoint = nil
        selectionStart = nil
        selectionEnd = nil
        render()
    }

    private func stroke(from a: CGPoint, to b: CGPoint) {
        guard layers.indices.contains(activeLayer),
              !layerLocked.indices.contains(activeLayer) || !layerLocked[activeLayer] else { return }
        if tool == .smudge {
            let source = layers[activeLayer]
            let delta = CGSize(width: b.x - a.x, height: b.y - a.y)
            let radius = max(8.0, width)
            layers[activeLayer] = renderLayer(source) { context in
                context.saveGState()
                context.addEllipse(in: CGRect(x: b.x - radius, y: b.y - radius, width: radius * 2, height: radius * 2))
                context.clip()
                context.setAlpha(0.55)
                source.draw(in: CGRect(x: delta.width, y: delta.height, width: canvasSize.width, height: canvasSize.height))
                context.restoreGState()
            }
            return
        }
        layers[activeLayer] = renderLayer(layers[activeLayer]) { context in
            context.setLineCap(squareBrushTip ? .square : .round)
            context.setLineJoin(squareBrushTip ? .miter : .round)
            context.setLineWidth(width)
            context.setBlendMode(tool == .eraser ? .clear : .normal)
            let strokeAlpha = brushOpacity * (tool == .watercolor ? 0.22 : 1.0)
            context.setStrokeColor(color.withAlphaComponent(strokeAlpha).cgColor)
            if tool == .spray {
                context.setFillColor(color.withAlphaComponent(brushOpacity).cgColor)
                let distance = hypot(b.x - a.x, b.y - a.y)
                let steps = max(1, Int(distance / max(2.0, width / 2)))
                for step in 0...steps {
                    let t = CGFloat(step) / CGFloat(steps)
                    let center = CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
                    for _ in 0..<max(8, Int(width * 1.5)) {
                        let angle = CGFloat.random(in: 0...(2 * .pi))
                        let radius = CGFloat.random(in: 0...width)
                        context.fillEllipse(in: CGRect(x: center.x + cos(angle) * radius - 1,
                                                       y: center.y + sin(angle) * radius - 1, width: 2, height: 2))
                    }
                }
            } else {
                context.move(to: a)
                context.addLine(to: b)
                context.strokePath()
            }
        }
    }

    private func drawShape(_ a: CGPoint, _ b: CGPoint) {
        layers[activeLayer] = renderLayer(layers[activeLayer]) { context in
            context.setStrokeColor(color.withAlphaComponent(brushOpacity).cgColor)
            context.setLineWidth(width)
            if dashedShapes { context.setLineDash(phase: 0, lengths: [max(2, width * 2), max(2, width)]) }
            let rect = CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(b.x - a.x), height: abs(b.y - a.y))
            switch tool {
            case .line:
                context.move(to: a); context.addLine(to: b); context.strokePath()
            case .rectangle:
                context.addRect(rect)
            case .ellipse:
                context.addEllipse(in: rect)
            case .star:
                context.addPath(Self.starPath(in: rect))
            case .heart:
                context.addPath(Self.heartPath(in: rect))
            case .roundedRectangle:
                context.addPath(UIBezierPath(roundedRect: rect, cornerRadius: min(rect.width, rect.height) * 0.16).cgPath)
            case .hexagon:
                context.addPath(Self.regularPolygonPath(in: rect, sides: 6))
            case .polygon:
                context.addPath(Self.regularPolygonPath(in: rect, sides: polygonSides))
            default: break
            }
            if tool == .line || !filledShapes { context.strokePath() } else { context.fillPath() }
        }
    }

    fileprivate static func starPath(in rect: CGRect) -> CGPath {
        let path = CGMutablePath()
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let outer = min(rect.width, rect.height) / 2
        let inner = outer * 0.42
        for index in 0..<10 {
            let radius = index.isMultiple(of: 2) ? outer : inner
            let angle = CGFloat(index) * .pi / 5 - .pi / 2
            let p = CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
            if index == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        path.closeSubpath()
        return path
    }

    fileprivate static func regularPolygonPath(in rect: CGRect, sides: Int) -> CGPath {
        let path = CGMutablePath()
        guard sides >= 3 else { return path }
        let center = CGPoint(x: rect.midX, y: rect.midY)
        for index in 0..<sides {
            let angle = CGFloat(index) * 2 * .pi / CGFloat(sides) - .pi / 2
            let point = CGPoint(x: center.x + cos(angle) * rect.width / 2,
                                y: center.y + sin(angle) * rect.height / 2)
            if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }

    private func drawGradient(_ a: CGPoint, _ b: CGPoint, radial: Bool) {
        let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                  colors: [color.withAlphaComponent(brushOpacity).cgColor, secondaryColor.withAlphaComponent(brushOpacity).cgColor] as CFArray,
                                  locations: [0, 1])
        guard let gradient else { return }
        layers[activeLayer] = renderLayer(layers[activeLayer]) { context in
            if radial {
                let radius = max(1, hypot(b.x - a.x, b.y - a.y))
                context.drawRadialGradient(gradient, startCenter: a, startRadius: 0,
                                           endCenter: a, endRadius: radius, options: [.drawsAfterEndLocation])
            } else {
                context.drawLinearGradient(gradient, start: a, end: b, options: [.drawsAfterEndLocation])
            }
        }
    }

    fileprivate static func heartPath(in rect: CGRect) -> CGPath {
        let path = CGMutablePath()
        let x = rect.minX, y = rect.minY, w = rect.width, h = rect.height
        path.move(to: CGPoint(x: x + w * 0.5, y: y + h * 0.92))
        path.addCurve(to: CGPoint(x: x + w * 0.08, y: y + h * 0.30), control1: CGPoint(x: x + w * 0.08, y: y + h * 0.72), control2: CGPoint(x: x - w * 0.02, y: y + h * 0.43))
        path.addCurve(to: CGPoint(x: x + w * 0.5, y: y + h * 0.24), control1: CGPoint(x: x + w * 0.18, y: y + h * 0.02), control2: CGPoint(x: x + w * 0.40, y: y + h * 0.08))
        path.addCurve(to: CGPoint(x: x + w * 0.92, y: y + h * 0.30), control1: CGPoint(x: x + w * 0.60, y: y + h * 0.08), control2: CGPoint(x: x + w * 1.02, y: y + h * 0.02))
        path.addCurve(to: CGPoint(x: x + w * 0.5, y: y + h * 0.92), control1: CGPoint(x: x + w * 1.02, y: y + h * 0.43), control2: CGPoint(x: x + w * 0.92, y: y + h * 0.72))
        path.closeSubpath()
        return path
    }

    private func moveLayer(by offset: CGSize) {
        guard layers.indices.contains(activeLayer),
              !layerLocked.indices.contains(activeLayer) || !layerLocked[activeLayer] else { return }
        let source = layers[activeLayer]
        layers[activeLayer] = renderLayer(Self.transparent(canvasSize)) { _ in
            source.draw(in: CGRect(x: offset.width, y: offset.height, width: canvasSize.width, height: canvasSize.height))
        }
    }

    private func clipLayer(_ a: CGPoint, _ b: CGPoint) {
        let rect = CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(b.x - a.x), height: abs(b.y - a.y)).integral
        guard rect.width > 1, rect.height > 1 else { return }
        selectedRect = rect
        render()
    }

    private func cropCanvas(_ a: CGPoint, _ b: CGPoint) {
        let rect = CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(b.x - a.x), height: abs(b.y - a.y)).integral
        guard rect.width > 1, rect.height > 1 else { return }
        snapshot()
        let oldSize = canvasSize
        let newSize = rect.size
        let f = UIGraphicsImageRendererFormat()
        f.scale = 1
        f.opaque = false
        layers = layers.map { image in
            UIGraphicsImageRenderer(size: newSize, format: f).image { _ in
                image.draw(in: CGRect(x: -rect.minX, y: -rect.minY, width: oldSize.width, height: oldSize.height))
            }
        }
        canvasSize = newSize
        canvas.frame = CGRect(origin: .zero, size: canvasSize)
        scroll.contentSize = canvasSize
        resetZoom()
    }

    private func floodFill(_ p: CGPoint) {
        guard let cgImage = layers[activeLayer].cgImage else { return }
        let w = cgImage.width, h = cgImage.height, row = cgImage.width * 4
        guard w * h <= 4_000_000 else {
            showError("Холст слишком большой", "Заливка ограничена холстами до 4 миллионов пикселей, чтобы не перегружать память.")
            return
        }
        let info = CGBitmapInfo.byteOrder32Big.union(CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue))
        var pixels = [UInt8](repeating: 0, count: h * row)
        let ok = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let ctx = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                      bytesPerRow: row, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: info.rawValue) else { return false }
            ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard ok else { return }
        let x = min(max(0, Int(p.x)), w - 1), y = min(max(0, Int(p.y)), h - 1)
        let start = (y * w + x) * 4
        let target = Array(pixels[start..<start + 4])
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, alpha: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &alpha)
        let replacement: [UInt8] = [UInt8(r * alpha * 255), UInt8(g * alpha * 255), UInt8(b * alpha * 255), UInt8(alpha * 255)]
        if target == replacement { return }
        var queue = [y * w + x]
        var visited = [Bool](repeating: false, count: w * h)
        var cursor = 0
        while cursor < queue.count {
            let index = queue[cursor]; cursor += 1
            if visited[index] { continue }
            let offset = index * 4
            let matches = (0..<4).allSatisfy { abs(Int(pixels[offset + $0]) - Int(target[$0])) <= fillTolerance }
            guard matches else { continue }
            visited[index] = true
            for i in 0..<4 { pixels[offset + i] = replacement[i] }
            let px = index % w, py = index / w
            if px + 1 < w { queue.append(index + 1) }
            if px > 0 { queue.append(index - 1) }
            if py + 1 < h { queue.append(index + w) }
            if py > 0 { queue.append(index - w) }
        }
        let image = pixels.withUnsafeMutableBytes { buffer -> CGImage? in
            guard let ctx = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                      bytesPerRow: row, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: info.rawValue) else { return nil }
            return ctx.makeImage()
        }
        if let image { layers[activeLayer] = UIImage(cgImage: image, scale: 1, orientation: .up) }
    }

    private func sample(_ p: CGPoint) -> UIColor? {
        guard let image = composite().cgImage else { return nil }
        let w = image.width, h = image.height, row = image.width * 4
        let info = CGBitmapInfo.byteOrder32Big.union(CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue))
        var bytes = [UInt8](repeating: 0, count: h * row)
        let ok = bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard let ctx = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                      bytesPerRow: row, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: info.rawValue) else { return false }
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard ok else { return nil }
        let x = min(max(0, Int(p.x)), w - 1), y = min(max(0, Int(p.y)), h - 1)
        let i = y * row + x * 4
        let a = CGFloat(bytes[i + 3]) / 255
        guard a > 0 else { return .clear }
        return UIColor(red: min(1.0, CGFloat(bytes[i]) / 255 / a),
                       green: min(1.0, CGFloat(bytes[i + 1]) / 255 / a),
                       blue: min(1.0, CGFloat(bytes[i + 2]) / 255 / a), alpha: a)
    }

    private func addText(at point: CGPoint) {
        let alert = UIAlertController(title: "Добавить текст", message: nil, preferredStyle: .alert)
        alert.message = "Введите надпись и размер шрифта в пикселях."
        alert.addTextField { $0.placeholder = "Текст" }
        alert.addTextField {
            $0.placeholder = "Размер шрифта"
            $0.keyboardType = .numberPad
            $0.text = String(Int(max(12, self.width * 3)))
        }
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        alert.addAction(UIAlertAction(title: "Добавить", style: .default) { [weak self, weak alert] _ in
            guard let self, let value = alert?.textFields?.first?.text, !value.isEmpty,
                  let rawSize = Double(alert?.textFields?.dropFirst().first?.text ?? ""),
                  rawSize.isFinite else { return }
            let fontSize = CGFloat(min(240, max(6, rawSize)))
            self.snapshot()
            self.layers[self.activeLayer] = self.renderLayer(self.layers[self.activeLayer]) { _ in
                let paragraph = NSMutableParagraphStyle()
                paragraph.alignment = self.textAlignment
                var attributes: [NSAttributedString.Key: Any] = [
                    .font: self.boldText ? UIFont.boldSystemFont(ofSize: fontSize) : UIFont.systemFont(ofSize: fontSize),
                    .foregroundColor: self.color.withAlphaComponent(self.brushOpacity),
                    .paragraphStyle: paragraph
                ]
                if self.outlinedText {
                    attributes[.strokeColor] = self.color
                    attributes[.strokeWidth] = -2.0
                }
                if self.shadowedText {
                    let shadow = NSShadow()
                    shadow.shadowColor = UIColor.black.withAlphaComponent(0.55)
                    shadow.shadowOffset = CGSize(width: 2, height: 2)
                    shadow.shadowBlurRadius = 3
                    attributes[.shadow] = shadow
                }
                (value as NSString).draw(at: point, withAttributes: attributes)
            }
            self.tool = .brush
            self.render()
        })
        present(alert, animated: true)
    }

    @objc private func toolTapped(_ sender: UIButton) {
        guard Tool.allCases.indices.contains(sender.tag) else { return }
        let selected = Tool.allCases[sender.tag]
        if selected == .stamp {
            importImage()
            tool = .brush
        } else {
            tool = selected
        }
        render()
    }

    @objc private func colorChanged() {
        color = colorWell.selectedColor ?? .black
        render()
    }

    @objc private func widthChanged() {
        width = CGFloat(slider.value)
        widthLabel.text = "\(Int(width)) px"
    }

    @objc private func toggleBrushTip(_ sender: UIButton) {
        squareBrushTip.toggle()
        sender.setTitle(squareBrushTip ? "Квадратная" : "Круглая", for: .normal)
    }

    @objc private func undoTapped() {
        guard let previous = undo.popLast() else { return }
        redo.append(Snapshot(layers: layers, opacities: layerOpacities, visibility: layerVisibility, names: layerNames, locks: layerLocked, blendModes: layerBlendModes, active: activeLayer, canvasSize: canvasSize, selection: selectedRect))
        layers = previous.layers
        layerOpacities = previous.opacities
        layerVisibility = previous.visibility
        layerNames = previous.names
        layerLocked = previous.locks
        layerBlendModes = previous.blendModes
        activeLayer = min(previous.active, layers.count - 1)
        canvasSize = previous.canvasSize
        selectedRect = previous.selection
        canvas.frame = CGRect(origin: .zero, size: canvasSize)
        scroll.contentSize = canvasSize
        resetZoom()
        render()
    }

    @objc private func redoTapped() {
        guard let next = redo.popLast() else { return }
        undo.append(Snapshot(layers: layers, opacities: layerOpacities, visibility: layerVisibility, names: layerNames, locks: layerLocked, blendModes: layerBlendModes, active: activeLayer, canvasSize: canvasSize, selection: selectedRect))
        layers = next.layers
        layerOpacities = next.opacities
        layerVisibility = next.visibility
        layerNames = next.names
        layerLocked = next.locks
        layerBlendModes = next.blendModes
        activeLayer = min(next.active, layers.count - 1)
        canvasSize = next.canvasSize
        selectedRect = next.selection
        canvas.frame = CGRect(origin: .zero, size: canvasSize)
        scroll.contentSize = canvasSize
        resetZoom()
        render()
    }

    @objc private func showLayers() {
        let manager = PocketPaintLayerManagerViewController(
            layers: layers, names: layerNames, opacities: layerOpacities,
            visibility: layerVisibility, selectedIndex: activeLayer
        )
        manager.delegate = self
        let navigation = UINavigationController(rootViewController: manager)
        navigation.modalPresentationStyle = .pageSheet
        navigation.setToolbarHidden(false, animated: false)
        if let sheet = navigation.sheetPresentationController {
            sheet.detents = [.medium(), .large()]
            sheet.prefersGrabberVisible = true
            sheet.preferredCornerRadius = 18
        }
        present(navigation, animated: true)
    }

    private func refreshLayerManager(_ manager: PocketPaintLayerManagerViewController) {
        manager.update(layers: layers, names: layerNames, opacities: layerOpacities,
                       visibility: layerVisibility, selectedIndex: activeLayer)
    }

    private func reorderLayer(from source: Int, to destination: Int) {
        guard layers.indices.contains(source), layers.indices.contains(destination), source != destination else { return }
        snapshot()
        func move<T>(_ values: inout [T]) {
            let value = values.remove(at: source)
            values.insert(value, at: destination)
        }
        move(&layers)
        move(&layerOpacities)
        move(&layerVisibility)
        move(&layerNames)
        move(&layerLocked)
        move(&layerBlendModes)
        activeLayer = destination
        selectedRect = nil
        render()
    }

    private func duplicateLayer() {
        guard layers.indices.contains(activeLayer), layers.count < 30 else {
            showError("Нельзя дублировать слой", "Достигнут предел в 30 слоёв.")
            return
        }
        snapshot()
        let insertAt = activeLayer + 1
        layers.insert(layers[activeLayer], at: insertAt)
        layerOpacities.insert(layerOpacities[activeLayer], at: insertAt)
        layerVisibility.insert(layerVisibility[activeLayer], at: insertAt)
        layerNames.insert(layerNames[activeLayer] + " копия", at: insertAt)
        layerLocked.insert(false, at: insertAt)
        layerBlendModes.insert(layerBlendModes[activeLayer], at: insertAt)
        activeLayer = insertAt
        selectedRect = nil
        render()
    }

    private func renameLayer() {
        guard layerNames.indices.contains(activeLayer) else { return }
        let alert = UIAlertController(title: "Переименовать слой", message: nil, preferredStyle: .alert)
        alert.addTextField { $0.text = self.layerNames[self.activeLayer]; $0.placeholder = "Название"; $0.clearButtonMode = .whileEditing }
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        alert.addAction(UIAlertAction(title: "Сохранить", style: .default) { [weak self, weak alert] _ in
            guard let self, let raw = alert?.textFields?.first?.text else { return }
            let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { return }
            self.snapshot(); self.layerNames[self.activeLayer] = String(name.prefix(48)); self.render()
        })
        present(alert, animated: true)
    }

    private func toggleLayerLock() {
        guard layerLocked.indices.contains(activeLayer) else { return }
        snapshot(); layerLocked[activeLayer].toggle(); render()
    }

    private func chooseLayerBlendMode() {
        guard layerBlendModes.indices.contains(activeLayer) else { return }
        let sheet = UIAlertController(title: "Режим наложения", message: layerNames[activeLayer], preferredStyle: .actionSheet)
        for mode in LayerBlend.allCases {
            sheet.addAction(UIAlertAction(title: "\(mode.rawValue)\(layerBlendModes[activeLayer] == mode ? " ✓" : "")", style: .default) { [weak self] _ in
                guard let self else { return }
                self.snapshot(); self.layerBlendModes[self.activeLayer] = mode; self.render()
            })
        }
        sheet.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        if let pop = sheet.popoverPresentationController { pop.sourceView = layerButton; pop.sourceRect = layerButton.bounds }
        present(sheet, animated: true)
    }

    private func toggleLayerVisibility() {
        guard layerVisibility.indices.contains(activeLayer) else { return }
        snapshot()
        layerVisibility[activeLayer].toggle()
        render()
    }

    private func setLayerOpacity() {
        guard layerOpacities.indices.contains(activeLayer) else { return }
        let alert = UIAlertController(title: "Прозрачность слоя", message: "От 0 до 100%", preferredStyle: .alert)
        alert.addTextField { field in
            field.keyboardType = .decimalPad
            field.text = String(Int(self.layerOpacities[self.activeLayer] * 100))
        }
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        alert.addAction(UIAlertAction(title: "Применить", style: .default) { [weak self, weak alert] _ in
            guard let self, let text = alert?.textFields?.first?.text,
                  let value = Double(text.replacingOccurrences(of: ",", with: ".")), value.isFinite else { return }
            self.snapshot()
            self.layerOpacities[self.activeLayer] = CGFloat(min(100, max(0, value)) / 100)
            self.render()
        })
        present(alert, animated: true)
    }

    private func chooseLayer() {
        let sheet = UIAlertController(title: "Выбрать слой", message: nil, preferredStyle: .actionSheet)
        for index in layers.indices.reversed() {
            let name = layerNames.indices.contains(index) ? layerNames[index] : "Слой \(index + 1)"
            let lock = layerLocked.indices.contains(index) && layerLocked[index] ? " 🔒" : ""
            sheet.addAction(UIAlertAction(title: "\(name)\(lock)\(index == activeLayer ? " ✓" : "")", style: .default) { [weak self] _ in
                self?.activeLayer = index
                self?.selectedRect = nil
                self?.render()
            })
        }
        sheet.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        if let pop = sheet.popoverPresentationController { pop.sourceView = layerButton; pop.sourceRect = layerButton.bounds }
        present(sheet, animated: true)
    }

    private func moveLayerOrder(_ delta: Int) {
        let target = activeLayer + delta
        guard layers.indices.contains(target) else { return }
        snapshot()
        layers.swapAt(activeLayer, target)
        layerOpacities.swapAt(activeLayer, target)
        layerVisibility.swapAt(activeLayer, target)
        layerNames.swapAt(activeLayer, target)
        layerLocked.swapAt(activeLayer, target)
        layerBlendModes.swapAt(activeLayer, target)
        activeLayer = target
        render()
    }

    private func mergeLayer() {
        guard activeLayer > 0 else { return }
        guard !layerLocked.indices.contains(activeLayer) || !layerLocked[activeLayer],
              !layerLocked.indices.contains(activeLayer - 1) || !layerLocked[activeLayer - 1] else {
            showError("Слой заблокирован", "Оба слоя должны быть разблокированы для объединения.")
            return
        }
        snapshot()
        let lowerIndex = activeLayer - 1
        let lower = layers[lowerIndex]
        let upper = layers[activeLayer]
        let lowerVisible = layerVisibility[lowerIndex]
        let upperVisible = layerVisibility[activeLayer]
        let lowerOpacity = layerOpacities[lowerIndex]
        let upperOpacity = layerOpacities[activeLayer]
        let lowerBlend = layerBlendModes[lowerIndex].cgMode
        let upperBlend = layerBlendModes[activeLayer].cgMode
        layers[lowerIndex] = renderLayer(Self.transparent(canvasSize)) { _ in
            let rect = CGRect(origin: .zero, size: canvasSize)
            if lowerVisible { lower.draw(in: rect, blendMode: lowerBlend, alpha: lowerOpacity) }
            if upperVisible { upper.draw(in: rect, blendMode: upperBlend, alpha: upperOpacity) }
        }
        layerOpacities[lowerIndex] = 1
        layerVisibility[lowerIndex] = lowerVisible || upperVisible
        layerNames[lowerIndex] = layerNames[lowerIndex] + " + " + layerNames[activeLayer]
        layerLocked[lowerIndex] = false
        layerBlendModes[lowerIndex] = .normal
        layers.remove(at: activeLayer)
        layerOpacities.remove(at: activeLayer)
        layerVisibility.remove(at: activeLayer)
        layerNames.remove(at: activeLayer)
        layerLocked.remove(at: activeLayer)
        layerBlendModes.remove(at: activeLayer)
        activeLayer -= 1
        render()
    }

    private func soloActiveLayer() {
        guard layerVisibility.indices.contains(activeLayer) else { return }
        snapshot()
        for index in layerVisibility.indices { layerVisibility[index] = index == activeLayer }
        render()
    }

    private func showAllLayers() {
        guard !layerVisibility.isEmpty else { return }
        snapshot()
        for index in layerVisibility.indices { layerVisibility[index] = true }
        render()
    }

    private func mergeVisibleLayers() {
        let visible = layers.indices.filter { layerVisibility[$0] }
        guard visible.count > 1 else {
            showError("Недостаточно слоёв", "Нужно как минимум два видимых слоя.")
            return
        }
        guard visible.allSatisfy({ !layerLocked[$0] }) else {
            showError("Есть заблокированный слой", "Снимите блокировку со всех видимых слоёв перед объединением.")
            return
        }
        snapshot()
        let merged = UIGraphicsImageRenderer(size: canvasSize, format: {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = false
            return format
        }()).image { _ in
            let rect = CGRect(origin: .zero, size: canvasSize)
            for index in visible {
                layers[index].draw(in: rect, blendMode: layerBlendModes[index].cgMode, alpha: layerOpacities[index])
            }
        }
        for index in visible.reversed() {
            layers.remove(at: index)
            layerOpacities.remove(at: index)
            layerVisibility.remove(at: index)
            layerNames.remove(at: index)
            layerLocked.remove(at: index)
            layerBlendModes.remove(at: index)
        }
        layers.append(merged)
        layerOpacities.append(1)
        layerVisibility.append(true)
        layerNames.append("Объединённые")
        layerLocked.append(false)
        layerBlendModes.append(.normal)
        activeLayer = layers.count - 1
        selectedRect = nil
        render()
    }

    private func deleteLayer() {
        guard layers.count > 1 else { return }
        guard !layerLocked.indices.contains(activeLayer) || !layerLocked[activeLayer] else {
            showError("Слой заблокирован", "Снимите блокировку перед удалением.")
            return
        }
        snapshot()
        layers.remove(at: activeLayer)
        layerOpacities.remove(at: activeLayer)
        layerVisibility.remove(at: activeLayer)
        layerNames.remove(at: activeLayer)
        layerLocked.remove(at: activeLayer)
        layerBlendModes.remove(at: activeLayer)
        activeLayer = min(activeLayer, layers.count - 1)
        render()
    }

    @objc private func importImage() {
        let oraType = UTType(filenameExtension: "ora") ?? .data
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.image, oraType], asCopy: true)
        picker.delegate = self
        present(picker, animated: true)
    }

    public func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let url = urls.first else { return }
        if url.pathExtension.lowercased() != "ora", layers.count >= 30 {
            showError("Слишком много слоёв", "В редакторе можно хранить не более 30 слоёв.")
            return
        }
        if url.pathExtension.lowercased() == "ora" {
            do { try importORA(from: url) }
            catch { showError("Не удалось открыть ORA", error.localizedDescription) }
            return
        }
        guard let image = UIImage(contentsOfFile: url.path) else { return }
        snapshot()
        layers.append(Self.normalized(image, to: canvasSize))
        layerOpacities.append(1)
        layerVisibility.append(true)
        layerNames.append("Импорт \(layers.count)")
        layerLocked.append(false)
        layerBlendModes.append(.normal)
        activeLayer = layers.count - 1
        render()
    }

    private func importORA(from url: URL) throws {
        guard let archive = Archive(url: url, accessMode: .read) else {
            throw NSError(domain: "ORA", code: 10, userInfo: [NSLocalizedDescriptionKey: "Файл не является корректным ZIP/OpenRaster-архивом."])
        }
        guard let stackEntry = archive["stack.xml"] else {
            throw NSError(domain: "ORA", code: 11, userInfo: [NSLocalizedDescriptionKey: "В архиве отсутствует stack.xml."])
        }
        var xmlData = Data()
        _ = try archive.extract(stackEntry) { xmlData.append($0) }
        let parserDelegate = ORAStackParser()
        let parser = XMLParser(data: xmlData)
        parser.delegate = parserDelegate
        parser.shouldResolveExternalEntities = false
        guard parser.parse(), let width = parserDelegate.width, let height = parserDelegate.height,
              width > 0, height > 0, width <= 4096, height <= 4096,
              width * height <= 16_000_000, !parserDelegate.layers.isEmpty else {
            throw NSError(domain: "ORA", code: 12, userInfo: [NSLocalizedDescriptionKey: parser.parserError?.localizedDescription ?? "Некорректная структура слоёв или размер холста."])
        }

        // ORA stores the topmost layer first; the editor stores the bottommost first.
        let ordered = Array(parserDelegate.layers.reversed()).prefix(30)
        var imported: [UIImage] = []
        var opacities: [CGFloat] = []
        var visibility: [Bool] = []
        var names: [String] = []
        var blendModes: [LayerBlend] = []
        for layer in ordered {
            let path = layer.source
            guard !path.hasPrefix("/"), !path.split(separator: "/").contains(".."),
                  let entry = archive[path] else {
                throw NSError(domain: "ORA", code: 13, userInfo: [NSLocalizedDescriptionKey: "Не найден безопасный файл слоя: \(path)"])
            }
            var data = Data()
            _ = try archive.extract(entry) { data.append($0) }
            guard let image = UIImage(data: data) else {
                throw NSError(domain: "ORA", code: 14, userInfo: [NSLocalizedDescriptionKey: "Не удалось прочитать слой: \(layer.name)"])
            }
            imported.append(Self.positioned(image, on: CGSize(width: width, height: height), x: layer.x, y: layer.y))
            opacities.append(layer.opacity)
            visibility.append(layer.visible)
            names.append(layer.name)
            let blend: LayerBlend
            switch layer.blendMode {
            case "svg:multiply": blend = .multiply
            case "svg:screen": blend = .screen
            case "svg:overlay": blend = .overlay
            case "svg:darken": blend = .darken
            case "svg:lighten": blend = .lighten
            default: blend = .normal
            }
            blendModes.append(blend)
        }
        guard !imported.isEmpty else {
            throw NSError(domain: "ORA", code: 15, userInfo: [NSLocalizedDescriptionKey: "В архиве нет доступных растровых слоёв."])
        }

        snapshot()
        canvasSize = CGSize(width: width, height: height)
        layers = imported
        layerOpacities = opacities
        layerVisibility = visibility
        layerNames = names
        layerLocked = Array(repeating: false, count: imported.count)
        layerBlendModes = blendModes
        activeLayer = layers.count - 1
        canvas.frame = CGRect(origin: .zero, size: canvasSize)
        scroll.contentSize = canvasSize
        resetZoom()
        render()
    }

    @objc private func showTransforms() {
        let sheet = UIAlertController(title: "Преобразование", message: nil, preferredStyle: .actionSheet)
        sheet.addAction(UIAlertAction(title: "Повернуть на 90°", style: .default) { [weak self] _ in
            guard let self else { return }
            self.transform(CGAffineTransform(translationX: self.canvasSize.height, y: 0).rotated(by: .pi / 2), swap: true)
        })
        sheet.addAction(UIAlertAction(title: "Отразить по горизонтали", style: .default) { [weak self] _ in
            guard let self else { return }
            self.transform(CGAffineTransform(translationX: self.canvasSize.width, y: 0).scaledBy(x: -1, y: 1))
        })
        sheet.addAction(UIAlertAction(title: "Отразить по вертикали", style: .default) { [weak self] _ in
            guard let self else { return }
            self.transform(CGAffineTransform(translationX: 0, y: self.canvasSize.height).scaledBy(x: 1, y: -1))
        })
        sheet.addAction(UIAlertAction(title: "Заливка фигур: \(filledShapes ? "вкл." : "выкл.")", style: .default) { [weak self] _ in
            guard let self else { return }
            self.filledShapes.toggle()
            self.render()
            self.showTransforms()
        })
        sheet.addAction(UIAlertAction(title: "Чувствительность заливки: \(fillTolerance)", style: .default) { [weak self] _ in self?.setFillTolerance() })
        sheet.addAction(UIAlertAction(title: "Непрозрачность кисти: \(Int(brushOpacity * 100))%", style: .default) { [weak self] _ in self?.setBrushOpacity() })
        sheet.addAction(UIAlertAction(title: "Второй цвет градиента", style: .default) { [weak self] _ in self?.chooseGradientColor() })
        sheet.addAction(UIAlertAction(title: "Количество сторон многоугольника: \(polygonSides)", style: .default) { [weak self] _ in self?.setPolygonSides() })
        sheet.addAction(UIAlertAction(title: "Пунктирные контуры: \(dashedShapes ? "вкл." : "выкл.")", style: .default) { [weak self] _ in
            guard let self else { return }
            self.dashedShapes.toggle()
            self.render()
            self.showTransforms()
        })
        sheet.addAction(UIAlertAction(title: "Настройки текста", style: .default) { [weak self] _ in self?.toggleTextWeight() })
        sheet.addAction(UIAlertAction(title: "Очистить активный слой", style: .destructive) { [weak self] _ in self?.clearActiveLayer() })
        sheet.addAction(UIAlertAction(title: "Залить весь активный слой", style: .default) { [weak self] _ in self?.fillActiveLayer() })
        sheet.addAction(UIAlertAction(title: "Фильтры и коррекция цвета", style: .default) { [weak self] _ in self?.showImageFilters() })
        sheet.addAction(UIAlertAction(title: "Обрезать по рисунку", style: .default) { [weak self] _ in self?.cropToArtwork() })
        sheet.addAction(UIAlertAction(title: "Изменить размер холста", style: .default) { [weak self] _ in self?.resizeCanvasPrompt() })
        if selectedRect != nil {
            sheet.addAction(UIAlertAction(title: "Копировать выделение", style: .default) { [weak self] _ in self?.copySelection(cut: false) })
            sheet.addAction(UIAlertAction(title: "Вырезать выделение", style: .default) { [weak self] _ in self?.copySelection(cut: true) })
            sheet.addAction(UIAlertAction(title: "Вставить скопированное", style: .default) { [weak self] _ in self?.pasteSelection() })
            sheet.addAction(UIAlertAction(title: "Переместить выделенный фрагмент", style: .default) { [weak self] _ in self?.moveSelectionPrompt() })
            sheet.addAction(UIAlertAction(title: "Масштабировать фрагмент", style: .default) { [weak self] _ in self?.scaleSelectionPrompt() })
            sheet.addAction(UIAlertAction(title: "Повернуть фрагмент на 90°", style: .default) { [weak self] _ in self?.rotateSelection() })
            sheet.addAction(UIAlertAction(title: "Отразить фрагмент по горизонтали", style: .default) { [weak self] _ in self?.flipSelection(horizontal: true) })
            sheet.addAction(UIAlertAction(title: "Отразить фрагмент по вертикали", style: .default) { [weak self] _ in self?.flipSelection(horizontal: false) })
            sheet.addAction(UIAlertAction(title: "Удалить содержимое выделения", style: .destructive) { [weak self] _ in self?.deleteSelection() })
            sheet.addAction(UIAlertAction(title: "Обрезать холст по выделению", style: .default) { [weak self] _ in
                guard let rect = self?.selectedRect else { return }
                self?.cropCanvas(rect.origin, CGPoint(x: rect.maxX, y: rect.maxY))
                self?.selectedRect = nil
                self?.render()
            })
            sheet.addAction(UIAlertAction(title: "Снять выделение", style: .default) { [weak self] _ in self?.selectedRect = nil; self?.render() })
        }
        sheet.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        if let pop = sheet.popoverPresentationController { pop.sourceView = transformButton; pop.sourceRect = transformButton.bounds }
        present(sheet, animated: true)
    }

    private func moveSelectionPrompt() {
        selectionNumberPrompt(title: "Переместить фрагмент", message: "Смещение в пикселях. Можно вводить отрицательные значения.",
                              fields: [("По X", "0"), ("По Y", "0")]) { values in
            self.transformSelectedFragment { rect in
                rect.offsetBy(dx: CGFloat(values[0]), dy: CGFloat(values[1]))
            }
        }
    }

    private func scaleSelectionPrompt() {
        selectionNumberPrompt(title: "Масштабировать фрагмент", message: "Размер в процентах от исходного. Например, 150 увеличит фрагмент в полтора раза.",
                              fields: [("Масштаб, %", "100")]) { values in
            let factor = CGFloat(min(800, max(5, values[0]))) / 100
            self.transformSelectedFragment { rect in
                let size = CGSize(width: max(1, rect.width * factor), height: max(1, rect.height * factor))
                return CGRect(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2,
                              width: size.width, height: size.height)
            }
        }
    }

    private func selectionNumberPrompt(title: String, message: String, fields: [(String, String)],
                                       apply: @escaping ([Double]) -> Void) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        for (placeholder, value) in fields {
            alert.addTextField {
                $0.placeholder = placeholder
                $0.text = value
                $0.keyboardType = .numbersAndPunctuation
            }
        }
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        alert.addAction(UIAlertAction(title: "Применить", style: .default) { [weak self, weak alert] _ in
            guard let self, let fields = alert?.textFields else { return }
            let values = fields.compactMap { Double(($0.text ?? "").replacingOccurrences(of: ",", with: ".")) }
            guard values.count == fields.count, values.allSatisfy({ $0.isFinite }) else {
                self.showError("Некорректное значение", "Введите числа для всех параметров.")
                return
            }
            apply(values)
        })
        present(alert, animated: true)
    }

    private func selectedPatch() -> (UIImage, CGRect)? {
        guard let rect = selectedRect, layers.indices.contains(activeLayer) else { return nil }
        let bounds = CGRect(origin: .zero, size: canvasSize)
        let clipped = rect.integral.intersection(bounds)
        guard clipped.width > 1, clipped.height > 1 else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let source = layers[activeLayer]
        let patch = UIGraphicsImageRenderer(size: clipped.size, format: format).image { _ in
            source.draw(in: CGRect(x: -clipped.minX, y: -clipped.minY,
                                   width: canvasSize.width, height: canvasSize.height))
        }
        return (patch, clipped)
    }

    private func transformSelectedFragment(destination: (CGRect) -> CGRect) {
        guard let (patch, sourceRect) = selectedPatch() else {
            showError("Нет выделенного фрагмента", "Сначала выделите область на активном слое.")
            return
        }
        let target = destination(sourceRect).standardized
        guard target.width > 0, target.height > 0,
              target.width <= canvasSize.width * 8, target.height <= canvasSize.height * 8 else {
            showError("Недопустимый размер", "Новый размер фрагмента слишком велик.")
            return
        }
        snapshot()
        let base = layers[activeLayer]
        layers[activeLayer] = renderLayer(base) { context in
            context.setBlendMode(.clear)
            context.fill(sourceRect)
            context.setBlendMode(.normal)
            patch.draw(in: target)
        }
        selectedRect = target.intersection(CGRect(origin: .zero, size: canvasSize))
        render()
    }

    private func rotateSelection() {
        guard let (patch, rect) = selectedPatch() else { return }
        let rotatedSize = CGSize(width: patch.size.height, height: patch.size.width)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let rotated = UIGraphicsImageRenderer(size: rotatedSize, format: format).image { context in
            context.cgContext.translateBy(x: rotatedSize.width, y: 0)
            context.cgContext.rotate(by: .pi / 2)
            patch.draw(in: CGRect(origin: .zero, size: patch.size))
        }
        let target = CGRect(x: rect.midX - rotatedSize.width / 2, y: rect.midY - rotatedSize.height / 2,
                            width: rotatedSize.width, height: rotatedSize.height)
        snapshot()
        let base = layers[activeLayer]
        layers[activeLayer] = renderLayer(base) { context in
            context.setBlendMode(.clear)
            context.fill(rect)
            context.setBlendMode(.normal)
            rotated.draw(in: target)
        }
        selectedRect = target.intersection(CGRect(origin: .zero, size: canvasSize))
        render()
    }

    private func flipSelection(horizontal: Bool) {
        guard let (patch, rect) = selectedPatch() else { return }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let flipped = UIGraphicsImageRenderer(size: patch.size, format: format).image { context in
            if horizontal {
                context.cgContext.translateBy(x: patch.size.width, y: 0)
                context.cgContext.scaleBy(x: -1, y: 1)
            } else {
                context.cgContext.translateBy(x: 0, y: patch.size.height)
                context.cgContext.scaleBy(x: 1, y: -1)
            }
            patch.draw(in: CGRect(origin: .zero, size: patch.size))
        }
        snapshot()
        let base = layers[activeLayer]
        layers[activeLayer] = renderLayer(base) { context in
            context.setBlendMode(.clear)
            context.fill(rect)
            context.setBlendMode(.normal)
            flipped.draw(in: rect)
        }
        selectedRect = rect
        render()
    }

    private func deleteSelection() {
        guard let (_, rect) = selectedPatch() else { return }
        snapshot()
        let base = layers[activeLayer]
        layers[activeLayer] = renderLayer(base) { context in
            context.setBlendMode(.clear)
            context.fill(rect)
        }
        selectedRect = nil
        render()
    }

    private func copySelection(cut: Bool) {
        guard let (patch, rect) = selectedPatch() else {
            showError("Нет выделения", "Сначала выделите область для копирования.")
            return
        }
        clipboardImage = patch
        guard cut else { return }
        snapshot()
        layers[activeLayer] = renderLayer(layers[activeLayer]) { context in
            context.setBlendMode(.clear)
            context.fill(rect)
        }
        render()
    }

    private func pasteSelection() {
        guard let patch = clipboardImage else {
            showError("Буфер пуст", "Сначала скопируйте выделенную область.")
            return
        }
        let origin = CGPoint(x: (canvasSize.width - patch.size.width) / 2,
                             y: (canvasSize.height - patch.size.height) / 2)
        let target = CGRect(origin: origin, size: patch.size)
        snapshot()
        layers[activeLayer] = renderLayer(layers[activeLayer]) { _ in
            patch.draw(in: target)
        }
        selectedRect = target.intersection(CGRect(origin: .zero, size: canvasSize))
        render()
    }

    private func showImageFilters() {
        let sheet = UIAlertController(title: "Фильтры и коррекция", message: "Применяются к активному слою.", preferredStyle: .actionSheet)
        sheet.addAction(UIAlertAction(title: "Чёрно-белый", style: .default) { [weak self] _ in self?.applyImageFilter("CIPhotoEffectNoir") })
        sheet.addAction(UIAlertAction(title: "Тональный", style: .default) { [weak self] _ in self?.applyImageFilter("CIPhotoEffectTonal") })
        sheet.addAction(UIAlertAction(title: "Сепия", style: .default) { [weak self] _ in self?.applyImageFilter("CISepiaTone") })
        sheet.addAction(UIAlertAction(title: "Инвертировать цвета", style: .default) { [weak self] _ in self?.applyImageFilter("CIColorInvert") })
        sheet.addAction(UIAlertAction(title: "Яркость и контраст", style: .default) { [weak self] _ in self?.adjustBrightnessContrast() })
        sheet.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        if let pop = sheet.popoverPresentationController {
            pop.sourceView = transformButton
            pop.sourceRect = transformButton.bounds
        }
        present(sheet, animated: true)
    }

    private func applyImageFilter(_ name: String) {
        guard layers.indices.contains(activeLayer), let source = layers[activeLayer].cgImage,
              let filter = CIFilter(name: name) else { return }
        filter.setValue(CIImage(cgImage: source), forKey: kCIInputImageKey)
        if name == "CISepiaTone" { filter.setValue(0.85, forKey: kCIInputIntensityKey) }
        guard let output = filter.outputImage,
              let cg = CIContext(options: [.useSoftwareRenderer: false]).createCGImage(output, from: output.extent) else {
            showError("Фильтр недоступен", "Не удалось обработать изображение.")
            return
        }
        snapshot()
        layers[activeLayer] = UIImage(cgImage: cg, scale: 1, orientation: .up)
        render()
    }

    private func adjustBrightnessContrast() {
        let alert = UIAlertController(title: "Яркость и контраст", message: "Яркость: от −1 до 1. Контраст: от 0 до 4.", preferredStyle: .alert)
        alert.addTextField {
            $0.placeholder = "Яркость (0)"
            $0.keyboardType = .numbersAndPunctuation
            $0.text = "0"
        }
        alert.addTextField {
            $0.placeholder = "Контраст (1)"
            $0.keyboardType = .numbersAndPunctuation
            $0.text = "1"
        }
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        alert.addAction(UIAlertAction(title: "Применить", style: .default) { [weak self, weak alert] _ in
            guard let self, let fields = alert?.textFields,
                  let brightness = Double(fields[0].text ?? ""),
                  let contrast = Double(fields[1].text ?? ""),
                  brightness.isFinite, contrast.isFinite else { return }
            guard let source = self.layers[self.activeLayer].cgImage,
                  let filter = CIFilter(name: "CIColorControls") else { return }
            filter.setValue(CIImage(cgImage: source), forKey: kCIInputImageKey)
            filter.setValue(min(1, max(-1, brightness)), forKey: kCIInputBrightnessKey)
            filter.setValue(min(4, max(0, contrast)), forKey: kCIInputContrastKey)
            guard let output = filter.outputImage,
                  let cg = CIContext(options: [.useSoftwareRenderer: false]).createCGImage(output, from: output.extent) else {
                self.showError("Коррекция не выполнена", "Не удалось обработать активный слой.")
                return
            }
            self.snapshot()
            self.layers[self.activeLayer] = UIImage(cgImage: cg, scale: 1, orientation: .up)
            self.render()
        })
        present(alert, animated: true)
    }

    private func chooseGradientColor() {
        let picker = UIColorPickerViewController()
        picker.delegate = self
        picker.selectedColor = secondaryColor
        present(picker, animated: true)
    }

    public func colorPickerViewControllerDidSelectColor(_ viewController: UIColorPickerViewController) {
        secondaryColor = viewController.selectedColor
        render()
    }

    private func setPolygonSides() {
        let alert = UIAlertController(title: "Многоугольник", message: "Количество сторон: от 3 до 12.", preferredStyle: .alert)
        alert.addTextField {
            $0.keyboardType = .numberPad
            $0.text = String(self.polygonSides)
        }
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        alert.addAction(UIAlertAction(title: "Применить", style: .default) { [weak self, weak alert] _ in
            guard let self, let value = Int(alert?.textFields?.first?.text ?? "") else { return }
            self.polygonSides = min(12, max(3, value))
            self.render()
        })
        present(alert, animated: true)
    }

    private func setBrushOpacity() {
        let alert = UIAlertController(title: "Непрозрачность кисти", message: "Значение от 1 до 100 процентов.", preferredStyle: .alert)
        alert.addTextField {
            $0.keyboardType = .numberPad
            $0.text = String(Int(self.brushOpacity * 100))
        }
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        alert.addAction(UIAlertAction(title: "Применить", style: .default) { [weak self, weak alert] _ in
            guard let self, let raw = Int(alert?.textFields?.first?.text ?? "") else { return }
            self.brushOpacity = CGFloat(min(100, max(1, raw))) / 100
            self.render()
        })
        present(alert, animated: true)
    }

    private func toggleTextWeight() {
        let sheet = UIAlertController(title: "Настройки текста", message: "Настройте начертание, контур, тень и выравнивание для следующей надписи.", preferredStyle: .actionSheet)
        sheet.addAction(UIAlertAction(title: "Начертание: \(boldText ? "полужирное" : "обычное")", style: .default) { [weak self] _ in
            self?.boldText.toggle()
        })
        sheet.addAction(UIAlertAction(title: "Контур: \(outlinedText ? "вкл." : "выкл.")", style: .default) { [weak self] _ in
            self?.outlinedText.toggle()
        })
        sheet.addAction(UIAlertAction(title: "Тень: \(shadowedText ? "вкл." : "выкл.")", style: .default) { [weak self] _ in
            self?.shadowedText.toggle()
        })
        sheet.addAction(UIAlertAction(title: "Выравнивание: слева", style: .default) { [weak self] _ in
            self?.textAlignment = .left
        })
        sheet.addAction(UIAlertAction(title: "Выравнивание: по центру", style: .default) { [weak self] _ in
            self?.textAlignment = .center
        })
        sheet.addAction(UIAlertAction(title: "Выравнивание: справа", style: .default) { [weak self] _ in
            self?.textAlignment = .right
        })
        sheet.addAction(UIAlertAction(title: "Готово", style: .cancel))
        if let pop = sheet.popoverPresentationController {
            pop.sourceView = transformButton
            pop.sourceRect = transformButton.bounds
        }
        present(sheet, animated: true)
    }

    private func clearActiveLayer() {
        guard layers.indices.contains(activeLayer) else { return }
        guard !layerLocked[activeLayer] else { showError("Слой заблокирован", "Снимите блокировку перед очисткой."); return }
        snapshot()
        layers[activeLayer] = Self.transparent(canvasSize)
        selectedRect = nil
        render()
    }

    private func fillActiveLayer() {
        guard layers.indices.contains(activeLayer) else { return }
        guard !layerLocked[activeLayer] else { showError("Слой заблокирован", "Снимите блокировку перед заливкой."); return }
        snapshot()
        let fillColor = color.withAlphaComponent(brushOpacity)
        layers[activeLayer] = renderLayer(layers[activeLayer]) { context in
            context.setFillColor(fillColor.cgColor)
            context.fill(CGRect(origin: .zero, size: canvasSize))
        }
        render()
    }

    private func setFillTolerance() {
        let alert = UIAlertController(title: "Чувствительность заливки",
                                      message: "0 — точное совпадение, 255 — максимальный допуск.",
                                      preferredStyle: .alert)
        alert.addTextField { field in
            field.keyboardType = .numberPad
            field.text = String(self.fillTolerance)
        }
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        alert.addAction(UIAlertAction(title: "Применить", style: .default) { [weak self, weak alert] _ in
            guard let self, let text = alert?.textFields?.first?.text,
                  let value = Int(text) else { return }
            self.fillTolerance = min(255, max(0, value))
            self.render()
        })
        present(alert, animated: true)
    }

    private func transform(_ t: CGAffineTransform, swap: Bool = false) {
        snapshot()
        let old = canvasSize
        let size = swap ? CGSize(width: old.height, height: old.width) : old
        let f = UIGraphicsImageRendererFormat()
        f.scale = 1
        f.opaque = false
        layers = layers.map { image in
            UIGraphicsImageRenderer(size: size, format: f).image { context in
                context.cgContext.concatenate(t)
                image.draw(in: CGRect(origin: .zero, size: old))
            }
        }
        canvasSize = size
        canvas.frame = CGRect(origin: .zero, size: size)
        scroll.contentSize = size
        resetZoom()
        render()
    }

    private func resizeCanvasPrompt() {
        let alert = UIAlertController(title: "Размер холста",
                                      message: "Изменение размера сохраняет рисунок по центру нового холста. Максимум — 4096×4096 и 16 млн пикселей.",
                                      preferredStyle: .alert)
        alert.addTextField {
            $0.placeholder = "Ширина"
            $0.keyboardType = .numberPad
            $0.text = String(Int(self.canvasSize.width))
        }
        alert.addTextField {
            $0.placeholder = "Высота"
            $0.keyboardType = .numberPad
            $0.text = String(Int(self.canvasSize.height))
        }
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        alert.addAction(UIAlertAction(title: "Изменить", style: .default) { [weak self, weak alert] _ in
            guard let self, let fields = alert?.textFields,
                  let width = Int(fields[0].text ?? ""), let height = Int(fields[1].text ?? ""),
                  (1...4096).contains(width), (1...4096).contains(height),
                  width * height <= 16_000_000 else {
                self?.showError("Недопустимый размер", "Ширина и высота должны быть от 1 до 4096, а площадь — не более 16 млн пикселей.")
                return
            }
            let newSize = CGSize(width: width, height: height)
            guard newSize != self.canvasSize else { return }
            self.snapshot()
            let oldSize = self.canvasSize
            let offset = CGPoint(x: (newSize.width - oldSize.width) / 2,
                                 y: (newSize.height - oldSize.height) / 2)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = false
            self.layers = self.layers.map { image in
                UIGraphicsImageRenderer(size: newSize, format: format).image { _ in
                    image.draw(in: CGRect(x: offset.x, y: offset.y,
                                          width: oldSize.width, height: oldSize.height))
                }
            }
            self.canvasSize = newSize
            self.selectedRect = nil
            self.canvas.frame = CGRect(origin: .zero, size: newSize)
            self.scroll.contentSize = newSize
            self.resetZoom()
            self.render()
        })
        present(alert, animated: true)
    }

    private func cropToArtwork() {
        guard let image = composite().cgImage else { return }
        let w = image.width, h = image.height, row = image.width * 4
        let info = CGBitmapInfo.byteOrder32Big.union(CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue))
        var bytes = [UInt8](repeating: 0, count: h * row)
        let ok = bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard let ctx = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                      bytesPerRow: row, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: info.rawValue) else { return false }
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard ok else { return }
        var minX = w, minY = h, maxX = -1, maxY = -1
        for y in 0..<h {
            for x in 0..<w where bytes[y * row + x * 4 + 3] > 0 {
                minX = min(minX, x); minY = min(minY, y)
                maxX = max(maxX, x); maxY = max(maxY, y)
            }
        }
        if maxX >= minX, maxY >= minY {
            cropCanvas(CGPoint(x: minX, y: minY), CGPoint(x: maxX + 1, y: maxY + 1))
        }
    }

    @objc private func export() {
        let sheet = UIAlertController(title: "Экспорт рисунка", message: nil, preferredStyle: .actionSheet)
        sheet.addAction(UIAlertAction(title: "PNG — прозрачность", style: .default) { [weak self] _ in self?.exportPNG() })
        sheet.addAction(UIAlertAction(title: "JPG — белый фон", style: .default) { [weak self] _ in self?.exportJPG() })
        sheet.addAction(UIAlertAction(title: "ORA — сохранить слои", style: .default) { [weak self] _ in self?.exportORA() })
        sheet.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        if let pop = sheet.popoverPresentationController { pop.barButtonItem = navigationItem.rightBarButtonItems?.last }
        present(sheet, animated: true)
    }

    private func exportPNG() {
        guard let data = composite().pngData() else { return }
        share(data, ext: "png")
    }

    private func exportJPG() {
        let f = UIGraphicsImageRendererFormat()
        f.scale = 1
        f.opaque = true
        let image = UIGraphicsImageRenderer(size: canvasSize, format: f).image { context in
            UIColor.white.setFill()
            context.cgContext.fill(CGRect(origin: .zero, size: canvasSize))
            composite().draw(in: CGRect(origin: .zero, size: canvasSize))
        }
        if let data = image.jpegData(compressionQuality: 0.92) { share(data, ext: "jpg") }
    }

    private func exportORA() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("PocketPaint-\(UUID().uuidString).ora")
        do {
            let archive = try Archive(url: url, accessMode: .create)
            try addEntry(archive, "mimetype", Data("image/openraster".utf8), .none)
            guard let merged = composite().pngData() else { throw NSError(domain: "ORA", code: 1) }
            try addEntry(archive, "mergedimage.png", merged)
            try addEntry(archive, "thumbnail.png", merged)
            var stack = ""
            for index in layers.indices.reversed() {
                guard let png = layers[index].pngData() else { continue }
                let path = "data/layer\(index).png"
                try addEntry(archive, path, png)
                let opacity = layerOpacities[index]
                let visibility = layerVisibility[index] ? "visible" : "hidden"
                let escapedName = layerNames[index].replacingOccurrences(of: "&", with: "&amp;")
                    .replacingOccurrences(of: "\"", with: "&quot;")
                    .replacingOccurrences(of: "<", with: "&lt;")
                    .replacingOccurrences(of: ">", with: "&gt;")
                let composite = layerBlendModes[index] == .normal ? "svg:src-over" :
                    (layerBlendModes[index] == .multiply ? "svg:multiply" :
                    (layerBlendModes[index] == .screen ? "svg:screen" :
                    (layerBlendModes[index] == .darken ? "svg:darken" :
                    (layerBlendModes[index] == .lighten ? "svg:lighten" : "svg:src-over"))))
                stack += "<layer name=\"\(escapedName)\" src=\"\(path)\" opacity=\"\(opacity)\" visibility=\"\(visibility)\" composite-op=\"\(composite)\"/>"
            }
            let xml = "<?xml version=\"1.0\" encoding=\"UTF-8\"?><image version=\"0.0.1\" w=\"\(Int(canvasSize.width))\" h=\"\(Int(canvasSize.height))\"><stack>\(stack)</stack></image>"
            try addEntry(archive, "stack.xml", Data(xml.utf8))
            share(url)
        } catch {
            showError("Не удалось экспортировать ORA", error.localizedDescription)
        }
    }

    private func addEntry(_ archive: Archive, _ name: String, _ data: Data,
                          _ compression: CompressionMethod = .deflate) throws {
        guard data.count <= Int(UInt32.max) else { throw NSError(domain: "ORA", code: 2) }
        try archive.addEntry(with: name, type: .file, uncompressedSize: UInt32(data.count),
                             compressionMethod: compression) { position, size in
            let start = Int(position)
            let end = min(data.count, start + size)
            return start < end ? data.subdata(in: start..<end) : Data()
        }
    }

    private func share(_ data: Data, ext: String) {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("PocketPaint-\(UUID().uuidString).\(ext)")
        do { try data.write(to: url, options: .atomic); share(url) }
        catch { showError("Не удалось экспортировать файл", error.localizedDescription) }
    }

    private func share(_ url: URL) {
        let activity = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        if let pop = activity.popoverPresentationController { pop.barButtonItem = navigationItem.rightBarButtonItems?.last }
        present(activity, animated: true)
    }

    @objc private func done() {
        completion(composite())
        navigationController?.popViewController(animated: true)
    }

    @objc private func cancel() {
        guard changed else { navigationController?.popViewController(animated: true); return }
        let alert = UIAlertController(title: "Отменить рисунок?", message: "Несохранённые изменения будут потеряны.", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Продолжить", style: .cancel))
        alert.addAction(UIAlertAction(title: "Отменить", style: .destructive) { [weak self] _ in
            self?.navigationController?.popViewController(animated: true)
        })
        present(alert, animated: true)
    }

    private func showError(_ title: String, _ message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "ОК", style: .default))
        present(alert, animated: true)
    }
}

private protocol PocketPaintLayerManagerDelegate: AnyObject {
    func layerManagerDidSelect(_ index: Int, manager: PocketPaintLayerManagerViewController)
    func layerManagerDidToggleVisibility(_ index: Int, manager: PocketPaintLayerManagerViewController)
    func layerManagerWillChangeOpacity(_ index: Int, manager: PocketPaintLayerManagerViewController)
    func layerManagerDidChangeOpacity(_ index: Int, value: CGFloat, manager: PocketPaintLayerManagerViewController)
    func layerManagerDidMove(_ source: Int, to destination: Int, manager: PocketPaintLayerManagerViewController)
    func layerManagerDidAdd(manager: PocketPaintLayerManagerViewController)
    func layerManagerDidDelete(manager: PocketPaintLayerManagerViewController)
    func layerManagerDidMerge(manager: PocketPaintLayerManagerViewController)
}

private final class PocketPaintLayerManagerViewController: UIViewController, UITableViewDataSource, UITableViewDelegate {
    weak var delegate: PocketPaintLayerManagerDelegate?
    private var layers: [UIImage]
    private var names: [String]
    private var opacities: [CGFloat]
    private var visibility: [Bool]
    private var selectedIndex: Int
    private let table = UITableView(frame: .zero, style: .insetGrouped)

    init(layers: [UIImage], names: [String], opacities: [CGFloat], visibility: [Bool], selectedIndex: Int) {
        self.layers = layers
        self.names = names
        self.opacities = opacities
        self.visibility = visibility
        self.selectedIndex = selectedIndex
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { return nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Слои"
        view.backgroundColor = CatroidMaterial3.background
        navigationItem.leftBarButtonItem = UIBarButtonItem(title: "Готово", style: .done, target: self, action: #selector(close))
        navigationItem.rightBarButtonItem = editButtonItem
        table.translatesAutoresizingMaskIntoConstraints = false
        table.dataSource = self
        table.delegate = self
        table.rowHeight = 76
        table.register(PocketPaintLayerCell.self, forCellReuseIdentifier: PocketPaintLayerCell.reuseID)
        view.addSubview(table)
        NSLayoutConstraint.activate([
            table.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            table.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            table.topAnchor.constraint(equalTo: view.topAnchor),
            table.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        let add = UIBarButtonItem(barButtonSystemItem: .add, target: self, action: #selector(addLayer))
        let merge = UIBarButtonItem(title: "Объединить", style: .plain, target: self, action: #selector(mergeLayers))
        let delete = UIBarButtonItem(barButtonSystemItem: .trash, target: self, action: #selector(deleteLayer))
        toolbarItems = [add, UIBarButtonItem.flexibleSpace(), merge, UIBarButtonItem.flexibleSpace(), delete]
        navigationController?.isToolbarHidden = false
        navigationController?.toolbar.tintColor = CatroidMaterial3.primary
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        navigationController?.isToolbarHidden = true
    }

    func update(layers: [UIImage], names: [String], opacities: [CGFloat], visibility: [Bool], selectedIndex: Int) {
        self.layers = layers
        self.names = names
        self.opacities = opacities
        self.visibility = visibility
        self.selectedIndex = selectedIndex
        if isViewLoaded { table.reloadData() }
    }

    func numberOfSections(in tableView: UITableView) -> Int { 1 }
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { layers.count }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: PocketPaintLayerCell.reuseID, for: indexPath) as! PocketPaintLayerCell
        let index = layers.count - 1 - indexPath.row
        cell.configure(image: layers[index], name: names.indices.contains(index) ? names[index] : "Слой \(index + 1)",
                       opacity: opacities.indices.contains(index) ? opacities[index] : 1,
                       visible: visibility.indices.contains(index) ? visibility[index] : true,
                       selected: index == selectedIndex, index: index)
        cell.onVisibility = { [weak self] row in
            guard let self else { return }
            self.delegate?.layerManagerDidToggleVisibility(row, manager: self)
        }
        cell.onOpacityStart = { [weak self] row in
            guard let self else { return }
            self.delegate?.layerManagerWillChangeOpacity(row, manager: self)
        }
        cell.onOpacity = { [weak self] row, value in
            guard let self else { return }
            self.delegate?.layerManagerDidChangeOpacity(row, value: value, manager: self)
        }
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        delegate?.layerManagerDidSelect(layers.count - 1 - indexPath.row, manager: self)
    }

    func tableView(_ tableView: UITableView, canMoveRowAt indexPath: IndexPath) -> Bool { true }

    func tableView(_ tableView: UITableView, moveRowAt sourceIndexPath: IndexPath, to destinationIndexPath: IndexPath) {
        let source = layers.count - 1 - sourceIndexPath.row
        let destination = layers.count - 1 - destinationIndexPath.row
        delegate?.layerManagerDidMove(source, to: destination, manager: self)
    }

    @objc private func close() { dismiss(animated: true) }
    @objc private func addLayer() { delegate?.layerManagerDidAdd(manager: self) }
    @objc private func deleteLayer() { delegate?.layerManagerDidDelete(manager: self) }
    @objc private func mergeLayers() { delegate?.layerManagerDidMerge(manager: self) }
}

private final class PocketPaintLayerCell: UITableViewCell {
    static let reuseID = "PocketPaintLayerCell"
    private let thumbnail = UIImageView()
    private let nameLabel = UILabel()
    private let opacityLabel = UILabel()
    private let opacitySlider = UISlider()
    private let visibilitySwitch = UISwitch()
    private var row = 0
    var onVisibility: ((Int) -> Void)?
    var onOpacityStart: ((Int) -> Void)?
    var onOpacity: ((Int, CGFloat) -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        selectionStyle = .default
        thumbnail.translatesAutoresizingMaskIntoConstraints = false
        thumbnail.contentMode = .scaleAspectFit
        thumbnail.backgroundColor = UIColor.secondarySystemBackground
        thumbnail.layer.cornerRadius = 6
        thumbnail.layer.borderWidth = 1
        thumbnail.layer.borderColor = UIColor.separator.cgColor
        thumbnail.clipsToBounds = true
        nameLabel.font = .systemFont(ofSize: 14, weight: .semibold)
        nameLabel.lineBreakMode = .byTruncatingTail
        opacityLabel.font = .systemFont(ofSize: 11, weight: .medium)
        opacityLabel.textColor = .secondaryLabel
        opacityLabel.textAlignment = .right
        opacitySlider.minimumValue = 0
        opacitySlider.maximumValue = 1
        opacitySlider.addTarget(self, action: #selector(opacityTouchDown), for: .touchDown)
        opacitySlider.addTarget(self, action: #selector(opacityChanged), for: .valueChanged)
        visibilitySwitch.addTarget(self, action: #selector(visibilityChanged), for: .valueChanged)

        let header = UIStackView(arrangedSubviews: [nameLabel, visibilitySwitch])
        header.axis = .horizontal
        header.alignment = .center
        header.spacing = 8
        let opacityRow = UIStackView(arrangedSubviews: [opacitySlider, opacityLabel])
        opacityRow.axis = .horizontal
        opacityRow.alignment = .center
        opacityRow.spacing = 8
        opacityLabel.widthAnchor.constraint(equalToConstant: 42).isActive = true
        let details = UIStackView(arrangedSubviews: [header, opacityRow])
        details.axis = .vertical
        details.spacing = 5
        details.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(thumbnail)
        contentView.addSubview(details)
        NSLayoutConstraint.activate([
            thumbnail.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 14),
            thumbnail.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            thumbnail.widthAnchor.constraint(equalToConstant: 52),
            thumbnail.heightAnchor.constraint(equalToConstant: 52),
            details.leadingAnchor.constraint(equalTo: thumbnail.trailingAnchor, constant: 12),
            details.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -12),
            details.centerYAnchor.constraint(equalTo: contentView.centerYAnchor)
        ])
    }

    required init?(coder: NSCoder) { return nil }

    func configure(image: UIImage, name: String, opacity: CGFloat, visible: Bool, selected: Bool, index: Int) {
        row = index
        thumbnail.image = image
        nameLabel.text = name
        opacitySlider.value = Float(min(1, max(0, opacity)))
        opacityLabel.text = "\(Int(opacitySlider.value * 100))%"
        visibilitySwitch.isOn = visible
        nameLabel.textColor = selected ? .systemBlue : .label
        accessoryType = selected ? .checkmark : .none
        accessibilityLabel = "\(name), \(visible ? "видимый" : "скрытый"), непрозрачность \(opacityLabel.text ?? "")"
    }

    @objc private func opacityTouchDown() { onOpacityStart?(row) }

    @objc private func opacityChanged() {
        opacityLabel.text = "\(Int(opacitySlider.value * 100))%"
        onOpacity?(row, CGFloat(opacitySlider.value))
    }

    @objc private func visibilityChanged() { onVisibility?(row) }
}

extension SpriteDrawingViewController: PocketPaintLayerManagerDelegate {
    func layerManagerDidSelect(_ index: Int, manager: PocketPaintLayerManagerViewController) {
        guard layers.indices.contains(index) else { return }
        activeLayer = index
        selectedRect = nil
        render()
        refreshLayerManager(manager)
    }

    func layerManagerDidToggleVisibility(_ index: Int, manager: PocketPaintLayerManagerViewController) {
        guard layerVisibility.indices.contains(index) else { return }
        snapshot()
        layerVisibility[index].toggle()
        render()
        refreshLayerManager(manager)
    }

    func layerManagerWillChangeOpacity(_ index: Int, manager: PocketPaintLayerManagerViewController) {
        guard layerOpacities.indices.contains(index) else { return }
        snapshot()
    }

    func layerManagerDidChangeOpacity(_ index: Int, value: CGFloat, manager: PocketPaintLayerManagerViewController) {
        guard layerOpacities.indices.contains(index) else { return }
        layerOpacities[index] = min(1, max(0, value))
        render()
    }

    func layerManagerDidMove(_ source: Int, to destination: Int, manager: PocketPaintLayerManagerViewController) {
        reorderLayer(from: source, to: destination)
        refreshLayerManager(manager)
    }

    func layerManagerDidAdd(manager: PocketPaintLayerManagerViewController) {
        guard layers.count < 30 else {
            showError("Достигнут предел", "Можно создать не более 30 слоёв.")
            return
        }
        snapshot()
        layers.append(Self.transparent(canvasSize))
        layerOpacities.append(1)
        layerVisibility.append(true)
        layerNames.append("Слой \(layers.count)")
        layerLocked.append(false)
        layerBlendModes.append(.normal)
        activeLayer = layers.count - 1
        render()
        refreshLayerManager(manager)
    }

    func layerManagerDidDelete(manager: PocketPaintLayerManagerViewController) {
        guard layers.count > 1 else {
            showError("Нельзя удалить", "На холсте должен остаться хотя бы один слой.")
            return
        }
        deleteLayer()
        refreshLayerManager(manager)
    }

    func layerManagerDidMerge(manager: PocketPaintLayerManagerViewController) {
        guard activeLayer > 0 else {
            showError("Нельзя объединить", "Выберите слой выше нижнего, чтобы объединить его с нижним.")
            return
        }
        mergeLayer()
        refreshLayerManager(manager)
    }
}

private final class ORAStackParser: NSObject, XMLParserDelegate {
    struct Layer {
        let name: String
        let source: String
        let opacity: CGFloat
        let visible: Bool
        let blendMode: String
        let x: Int
        let y: Int
    }

    private struct GroupState {
        let opacity: Double
        let visible: Bool
    }

    private(set) var width: Int?
    private(set) var height: Int?
    private(set) var layers: [Layer] = []
    private var groups: [GroupState] = []

    func parser(_ parser: XMLParser, didStartElement elementName: String,
                namespaceURI: String?, qualifiedName qName: String?,
                attributes attributeDict: [String: String] = [:]) {
        switch elementName {
        case "image":
            width = Int(attributeDict["w"] ?? "")
            height = Int(attributeDict["h"] ?? "")
        case "stack":
            let parent = groups.last ?? GroupState(opacity: 1, visible: true)
            let ownOpacity = Self.opacity(attributeDict["opacity"])
            let ownVisible = Self.isVisible(attributeDict["visibility"])
            groups.append(GroupState(opacity: parent.opacity * ownOpacity,
                                     visible: parent.visible && ownVisible))
        case "layer":
            guard let source = attributeDict["src"], !source.isEmpty else { return }
            let parent = groups.last ?? GroupState(opacity: 1, visible: true)
            let ownOpacity = Self.opacity(attributeDict["opacity"])
            let ownVisible = Self.isVisible(attributeDict["visibility"])
            layers.append(Layer(name: attributeDict["name"] ?? "Слой",
                                source: source,
                                opacity: CGFloat(parent.opacity * ownOpacity),
                                visible: parent.visible && ownVisible,
                                blendMode: attributeDict["composite-op"] ?? "svg:src-over",
                                x: Int(attributeDict["x"] ?? "") ?? 0,
                                y: Int(attributeDict["y"] ?? "") ?? 0))
        default:
            break
        }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String,
                namespaceURI: String?, qualifiedName qName: String?) {
        if elementName == "stack", !groups.isEmpty { groups.removeLast() }
    }

    private static func opacity(_ value: String?) -> Double {
        guard let value, let parsed = Double(value), parsed.isFinite else { return 1 }
        return min(1, max(0, parsed))
    }

    private static func isVisible(_ value: String?) -> Bool {
        (value ?? "visible").lowercased() != "hidden"
    }
}

private final class PocketPaintCanvasView: UIView {
    var image: UIImage?
    var previewStart: CGPoint?
    var previewEnd: CGPoint?
    var previewColor: UIColor = .black
    var previewWidth: CGFloat = 4
    var previewKind: String?
    var previewDashed = false
    var selectionRect: CGRect?
    var cursorPosition: CGPoint?
    var cursorActiveColor: UIColor = .systemBlue
    var cursorSquare = false
    var onBegin: ((CGPoint) -> Void)?
    var onMove: ((CGPoint) -> Void)?
    var onEnd: ((CGPoint) -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false
        isMultipleTouchEnabled = false
    }

    required init?(coder: NSCoder) { return nil }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        let tile: CGFloat = 18
        for y in stride(from: 0, to: bounds.height, by: tile) {
            for x in stride(from: 0, to: bounds.width, by: tile) {
                let light = (Int(x / tile) + Int(y / tile)).isMultiple(of: 2)
                context.setFillColor((light ? UIColor(white: 0.91, alpha: 1) : .white).cgColor)
                context.fill(CGRect(x: x, y: y, width: tile, height: tile))
            }
        }
        image?.draw(in: bounds)
        if let selected = selectionRect {
            context.saveGState()
            context.setStrokeColor(UIColor.systemBlue.cgColor)
            context.setLineWidth(1.5)
            context.setLineDash(phase: 0, lengths: [5, 3])
            context.stroke(selected)
            context.restoreGState()
        }
        if let cursor = cursorPosition {
            let radius = max(9, previewWidth / 2 + 5)
            context.saveGState()
            context.setLineWidth(2)
            context.setStrokeColor(UIColor(white: 0.18, alpha: 0.95).cgColor)
            let frame = CGRect(x: cursor.x - radius, y: cursor.y - radius, width: radius * 2, height: radius * 2)
            if cursorSquare { context.stroke(frame) } else { context.strokeEllipse(in: frame) }
            context.setStrokeColor(UIColor.white.cgColor)
            context.setLineWidth(1)
            let inner = frame.insetBy(dx: 2, dy: 2)
            if cursorSquare { context.stroke(inner) } else { context.strokeEllipse(in: inner) }
            context.setStrokeColor(cursorActiveColor.cgColor)
            context.setLineWidth(2)
            let reach = radius + 7
            for angle in [CGFloat(0), .pi / 2, .pi, .pi * 1.5] {
                let p1 = CGPoint(x: cursor.x + cos(angle) * (radius + 3), y: cursor.y + sin(angle) * (radius + 3))
                let p2 = CGPoint(x: cursor.x + cos(angle) * reach, y: cursor.y + sin(angle) * reach)
                context.move(to: p1); context.addLine(to: p2); context.strokePath()
            }
            context.restoreGState()
        }
        guard let a = previewStart, let b = previewEnd, let kind = previewKind else { return }
        context.setStrokeColor(previewColor.cgColor)
        context.setLineWidth(previewWidth)
        if previewDashed { context.setLineDash(phase: 0, lengths: [max(2, previewWidth * 2), max(2, previewWidth)]) }
        let box = CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(b.x - a.x), height: abs(b.y - a.y))
        switch kind {
        case "Линия":
            context.move(to: a); context.addLine(to: b); context.strokePath()
        case "Прямоугольник":
            context.stroke(box)
        case "Эллипс":
            context.strokeEllipse(in: box)
        case "Звезда":
            context.addPath(SpriteDrawingViewController.starPath(in: box)); context.strokePath()
        case "Сердце":
            context.addPath(SpriteDrawingViewController.heartPath(in: box)); context.strokePath()
        case "Скруглённый прямоугольник":
            context.addPath(UIBezierPath(roundedRect: box, cornerRadius: min(box.width, box.height) * 0.16).cgPath); context.strokePath()
        case "Шестиугольник":
            context.addPath(SpriteDrawingViewController.regularPolygonPath(in: box, sides: 6)); context.strokePath()
        case "Многоугольник":
            context.addPath(SpriteDrawingViewController.regularPolygonPath(in: box, sides: 5)); context.strokePath()
        case "Линейный градиент", "Радиальный градиент":
            context.setStrokeColor(previewColor.withAlphaComponent(0.7).cgColor)
            context.move(to: a); context.addLine(to: b); context.strokePath()
        case "Выделение", "Обрезка":
            context.setLineDash(phase: 0, lengths: [7, 4])
            context.stroke(box)
        default: break
        }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let p = touches.first?.location(in: self) { onBegin?(p) }
    }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let p = touches.first?.location(in: self) { onMove?(p) }
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let p = touches.first?.location(in: self) { onEnd?(p) }
    }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let p = touches.first?.location(in: self) { onEnd?(p) }
    }
}
