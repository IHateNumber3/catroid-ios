import UIKit
import CoreGraphics

/// Loads original Pocket Code Android drawables bundled by the XcodeGen resource target.
/// Android nine-patch guide pixels are removed and translated into UIKit stretch insets.
public enum PocketCodeAndroidAssets {
    private static let lock = NSLock()
    private static var imageCache: [String: UIImage] = [:]
    private static var layoutXMLCache: [String: String] = [:]
    private static var androidStringCache: [String: String] = [:]
    private static var androidStyleCache: [String: [String: String]] = [:]
    private static var androidDimensionCache: [String: CGFloat] = [:]
    private static let densities: [(folder: String, scale: CGFloat)] = [
        ("drawable-xhdpi", 2), ("drawable-hdpi", 1.5), ("drawable-mdpi", 1),
        ("drawable-xxhdpi", 3), ("drawable-xxxhdpi", 4)
    ]

    private static var bundledResourceURLs: [URL] = {
        guard let root = Bundle.main.resourceURL,
              let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil) else { return [] }
        var urls: [URL] = []
        for case let url as URL in enumerator {
            urls.append(url)
        }
        return urls
    }()

    private static func resourceURL(named filename: String, in folder: String? = nil) -> URL? {
        bundledResourceURLs.first { url in
            guard url.lastPathComponent == filename else { return false }
            guard let folder else { return true }
            return url.path.contains("/\(folder)/")
        }
    }

    /// Small divider/ripple mark from Android drawable/ic_ripples.xml (20dp × 25.636dp).
    public static func spriteRipplesIcon() -> UIImage {
        let size = CGSize(width: 20, height: 26)
        return UIGraphicsImageRenderer(size: size).image { context in
            let cg = context.cgContext
            cg.scaleBy(x: size.width / 31.458, y: size.height / 25.636)
            let stroke = UIColor(red: 4/255, green: 34/255, blue: 44/255, alpha: 1).cgColor
            cg.setFillColor(stroke)
            for y: CGFloat in [0, 6, 12, 18] {
                cg.fill(CGRect(x: 0, y: y, width: 31.458, height: 1))
                cg.fill(CGRect(x: 0, y: y, width: 1.5, height: 7.636))
                cg.fill(CGRect(x: 29.958, y: y, width: 1.5, height: 7.636))
            }
        }
    }

    /// Renders the original Android category vector drawable (40dp CategoryIconStyle).
    public static func categoryIcon(for category: String, tint: UIColor = .white) -> UIImage? {
        guard let filename = androidCategoryIconFilename(for: category),
              let url = resourceURL(named: filename),
              let xml = try? String(contentsOf: url, encoding: .utf8),
              let viewportWidth = vectorDimension("viewportWidth", in: xml),
              let viewportHeight = vectorDimension("viewportHeight", in: xml) else { return nil }

        let pattern = #"android:pathData="([^"]+)""#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(xml.startIndex..<xml.endIndex, in: xml)
        let matches = regex.matches(in: xml, range: range)
        guard !matches.isEmpty else { return nil }

        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 40))
        return renderer.image { context in
            context.cgContext.scaleBy(x: 40 / viewportWidth, y: 40 / viewportHeight)
            tint.setFill()
            for match in matches {
                guard let pathRange = Range(match.range(at: 1), in: xml) else { continue }
                var parser = AndroidVectorPathParser(data: String(xml[pathRange]))
                parser.parse().fill()
            }
        }
    }

    private static func vectorDimension(_ name: String, in xml: String) -> CGFloat? {
        let pattern = #"android:\#(name)="([0-9.]+)""#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: xml, range: NSRange(xml.startIndex..<xml.endIndex, in: xml)),
              let valueRange = Range(match.range(at: 1), in: xml),
              let value = Double(xml[valueRange]), value > 0 else { return nil }
        return CGFloat(value)
    }

    private static func androidCategoryIconFilename(for category: String) -> String? {
        let name: String
        switch category {
        case "События": name = "ic_event_pos"
        case "Движение": name = "ic_motion_pos"
        case "Образы", "Внешний вид": name = "ic_look_pos"
        case "Звук", "Звук и речь": name = "ic_sound_pos"
        case "Управление", "Условия": name = "ic_control_pos"
        case "Данные": name = "ic_data_pos"
        case "Устройство": name = "ic_device_pos"
        case "Лазерный резак": name = "ic_pen_pos"
        case "Тестирование": name = "ic_data_pos"
        case "Перо", "Плоттер": name = "ic_pen_pos"
        case "AR.Drone 2.0", "Jumping Sumo": name = "ic_ardrone_pos"
        case "LEGO NXT", "LEGO EV3": name = "ic_legonxt_pos"
        case "Вышивка": name = "ic_embroidery_pos"
        case "Phiro": name = "ic_phiro_pos"
        case "Arduino": name = "ic_arduino_pos"
        case "Chromecast": name = "ic_chromecast_pos"
        case "Raspberry Pi": name = "ic_raspberrypi_pos"
        case "Ваши блоки": name = "ic_your_brick_pos"
        default: return nil
        }
        return name + ".xml"
    }

    /// Raster form of Android res/drawable/brick_categories_*.xml vector backgrounds.
    public static func categoryBackground(for category: String) -> UIImage? {
        guard let hex = androidCategoryHex(for: category) else { return nil }
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 348, height: 90))
        return renderer.image { context in
            let cg = context.cgContext
            cg.scaleBy(x: 1, y: 90.0 / 71.941)
            let color = UIColor(
                red: CGFloat((hex >> 16) & 0xff) / 255,
                green: CGFloat((hex >> 8) & 0xff) / 255,
                blue: CGFloat(hex & 0xff) / 255,
                alpha: 1
            )
            let bottomBorderY: CGFloat = hex == 0x408ac5 ? 89 : 87
            cg.setFillColor(color.cgColor)
            cg.fill(CGRect(x: 0, y: 2, width: 348, height: 87))
            cg.setFillColor(UIColor(red: 1, green: 1, blue: 1, alpha: 0.4).cgColor)
            cg.fill(CGRect(x: 0, y: 2, width: 348, height: 1))
            cg.setFillColor(UIColor(red: 56.0/255.0, green: 56.0/255.0, blue: 56.0/255.0, alpha: 0.75).cgColor)
            cg.fill(CGRect(x: 0, y: 1, width: 348, height: 1))
            cg.setFillColor(UIColor(red: 34.0/255.0, green: 34.0/255.0, blue: 34.0/255.0, alpha: 1).cgColor)
            cg.fill(CGRect(x: 0, y: bottomBorderY, width: 348, height: 1))
        }
    }

    private static func androidCategoryHex(for category: String) -> UInt32? {
        switch category {
        case "Движение", "Физика": return 0x408ac5
        case "Образы", "Внешний вид": return 0x6b9c49
        case "Звук", "Звук и речь": return 0x8f4cba
        case "Управление", "Условия": return 0xf99761
        case "Данные", "Тестирование": return 0xf24e50
        case "События": return 0xcf5717
        case "Устройство", "Arduino", "Raspberry Pi": return 0x95750c
        case "Перо": return 0x305716
        case "Плоттер": return 0x910d06
        case "Лазерный резак": return 0xaa274e
        case "AR.Drone 2.0", "Jumping Sumo": return 0xaea626
        case "LEGO NXT", "LEGO EV3": return 0xfccb41
        case "Вышивка": return 0xcf7aa6
        case "Phiro": return 0x26a6ae
        case "Chromecast": return 0x866a4e
        case "Ваши блоки": return 0x395cab
        case "Недавно использованные": return 0xaaaaaa
        default: return nil
        }
    }

    public static func brickBackground(for category: String, height: Int = 1) -> UIImage? {
        guard (1...3).contains(height) else { return nil }
        // The Android XML layer-list is the source of truth for block geometry.
        // It draws the real top/bottom lips, left connector marks and category fill.
        // Ordinary Control-category bricks use the regular Android light-orange
        // brick XML. Only CompositeBrick containers use the special control shape.
        guard let color = androidBrickColor(for: category) else { return nil }
        if let xmlDrawable = androidBrickDrawable(for: category, height: height) {
            return xmlDrawable
        }
        let candidates = height == 3 ? [3, 2, 1] : (height == 2 ? [2, 1] : [1])
        for candidate in candidates {
            if let image = ninePatch(named: "brick_\(candidate)h_\(color).9.png") { return image }
        }
        return nil
    }

    /// Original brown Android event-script header backgrounds (one- or two-row).
    public static func eventHeaderBackground(height: Int = 1) -> UIImage? {
        guard (1...2).contains(height) else { return nil }
        return ninePatch(named: "brick_brown_\(height)h_when_9.9.png")
    }

    public static func controlBrickBackground(height: Int) -> UIImage? {
        guard (1...2).contains(height) else { return nil }
        if let image = androidBrickDrawable(for: "Управление", height: height, control: true) { return image }
        return ninePatch(named: "brick_control_\(height)h.9.png")
    }

    /// Rasterizes the original Android layer-list/vector XML at runtime instead of
    /// substituting a flat category tint. Nine-patch assets remain a fallback.
    public static func androidBrickDrawable(for category: String, height: Int = 1, control: Bool = false) -> UIImage? {
        guard (1...3).contains(height), let color = androidBrickColor(for: category) else { return nil }
        var names: [String] = []
        if control {
            if height <= 2 {
                names.append("brick_\(color)_\(height)h_control.xml")
                if color != "lightorange" { names.append("brick_lightorange_\(height)h_control.xml") }
                names.append("brick_white_\(height)h_control.xml")
            }
        } else {
            names.append("brick_\(color)_\(height)h.xml")
            if height == 1 && color == "raspberry" { names.append("brick_1h_raspberry.xml") }
            if height == 1 && color == "winered" { names.append("brick_1h_winered.xml") }
        }
        for name in names {
            guard let url = resourceURL(named: name),
                  let xml = try? String(contentsOf: url, encoding: .utf8),
                  let image = AndroidLayerListXMLRenderer.render(xml: xml, height: height, fallbackColor: color) else { continue }
            return image
        }
        return nil
    }

    /// Original Android res/layout/brick_*.xml, bundled by the XcodeGen resource target.
    public static func androidLayoutXML(named filename: String) -> String? {
        lock.lock()
        if let cached = layoutXMLCache[filename] { lock.unlock(); return cached }
        lock.unlock()
        // Prefer the default Pocket Code layout; layout-ar is only a fallback.
        guard let url = resourceURL(named: filename, in: "layout")
                ?? resourceURL(named: filename, in: "layout-ar"),
              let xml = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        lock.lock()
        layoutXMLCache[filename] = xml
        lock.unlock()
        return xml
    }

    private static func androidBrickLayoutStyle(named filename: String) -> [String: String] {
        guard let xml = androidLayoutXML(named: filename) else { return [:] }
        let pattern = #"<org\.catrobat\.catroid\.ui\.BrickLayout\b[^>]*style="([^"]+)""#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: xml, range: NSRange(xml.startIndex..<xml.endIndex, in: xml)),
              let styleRange = Range(match.range(at: 1), in: xml) else { return [:] }
        let styleName = String(xml[styleRange]).replacingOccurrences(of: "@style/", with: "")
        return androidStyleAttributes(named: styleName)
    }

    /// Read the actual minimum height declared by the BrickLayout's Android style.
    public static func androidLayoutMinimumHeight(named filename: String) -> CGFloat? {
        let style = androidBrickLayoutStyle(named: filename)
        guard let dimension = style["android:minHeight"], dimension.hasPrefix("@dimen/") else { return nil }
        return androidDimension(named: String(dimension.dropFirst(7)))
    }

    /// Load the exact nine-patch background referenced by the brick's Android style.
    public static func androidLayoutBackground(named filename: String) -> UIImage? {
        let style = androidBrickLayoutStyle(named: filename)
        guard let resource = style["android:background"],
              resource.hasPrefix("@drawable/") else { return nil }
        let drawableName = String(resource.dropFirst(10))
        return ninePatch(named: drawableName + ".9.png")
            ?? drawable(named: drawableName + ".png")
    }

    /// Preload every real Pocket Code brick layout at app startup so the editor never
    /// has to discover and read its XML files while the user is scrolling the palette.
    @discardableResult
    public static func preloadBrickLayouts() -> Int {
        var loaded: [String: String] = [:]
        for url in bundledResourceURLs where url.deletingLastPathComponent().lastPathComponent == "layout" {
            let filename = url.lastPathComponent
            guard filename.hasPrefix("brick_"), filename.hasSuffix(".xml"),
                  let xml = try? String(contentsOf: url, encoding: .utf8) else { continue }
            loaded[filename] = xml
        }
        lock.lock()
        for (filename, xml) in loaded { layoutXMLCache[filename] = xml }
        lock.unlock()
        return loaded.count
    }

    /// Read a named Android style and return its item values without compiling Android resources.
    public static func androidStyleAttributes(named styleName: String) -> [String: String] {
        lock.lock()
        if let cached = androidStyleCache[styleName] { lock.unlock(); return cached }
        lock.unlock()
        guard let url = resourceURL(named: "styles.xml", in: "values"),
              let data = try? Data(contentsOf: url) else { return [:] }
        final class StyleLookup: NSObject, XMLParserDelegate {
            let target: String
            var values: [String: String] = [:]
            var parent: String?
            private var inside = false
            private var itemName: String?
            private var itemText = ""
            init(target: String) { self.target = target }
            func parser(_ parser: XMLParser, didStartElement elementName: String,
                        namespaceURI: String?, qualifiedName qName: String?,
                        attributes attributesDict: [String: String] = [:]) {
                if elementName == "style", attributesDict["name"] == target {
                    inside = true
                    parent = attributesDict["parent"]
                }
                if inside && elementName == "item" {
                    itemName = attributesDict["name"]
                    itemText = ""
                }
            }
            func parser(_ parser: XMLParser, foundCharacters string: String) {
                if itemName != nil { itemText += string }
            }
            func parser(_ parser: XMLParser, didEndElement elementName: String,
                        namespaceURI: String?, qualifiedName qName: String?) {
                if elementName == "item", let name = itemName {
                    values[name] = itemText.trimmingCharacters(in: .whitespacesAndNewlines)
                    itemName = nil
                }
                if elementName == "style" && inside { inside = false }
            }
        }
        let lookup = StyleLookup(target: styleName)
        let parser = XMLParser(data: data)
        parser.delegate = lookup
        _ = parser.parse()
        var result: [String: String] = [:]
        if let parent = lookup.parent {
            let parentName = parent.replacingOccurrences(of: "@style/", with: "")
            if parentName != styleName { result = androidStyleAttributes(named: parentName) }
        }
        result.merge(lookup.values) { _, child in child }
        lock.lock()
        androidStyleCache[styleName] = result
        lock.unlock()
        return result
    }

    /// Resolve an Android dimension resource into UIKit points (1dp = 1pt at the design scale).
    public static func androidDimension(named name: String) -> CGFloat? {
        lock.lock()
        if let cached = androidDimensionCache[name] { lock.unlock(); return cached }
        lock.unlock()
        guard let url = resourceURL(named: "dimens.xml", in: "values"),
              let xml = try? String(contentsOf: url, encoding: .utf8),
              let data = xml.data(using: .utf8) else { return nil }
        final class DimensionLookup: NSObject, XMLParserDelegate {
            let target: String
            var value: CGFloat?
            private var inside = false
            private var text = ""
            init(target: String) { self.target = target }
            func parser(_ parser: XMLParser, didStartElement elementName: String,
                        namespaceURI: String?, qualifiedName qName: String?,
                        attributes attributesDict: [String: String] = [:]) {
                if elementName == "dimen", attributesDict["name"] == target {
                    inside = true
                    text = ""
                }
            }
            func parser(_ parser: XMLParser, foundCharacters string: String) {
                if inside { text += string }
            }
            func parser(_ parser: XMLParser, didEndElement elementName: String,
                        namespaceURI: String?, qualifiedName qName: String?) {
                if elementName == "dimen", inside {
                    let number = text.trimmingCharacters(in: .whitespacesAndNewlines)
                        .replacingOccurrences(of: "dp", with: "")
                        .replacingOccurrences(of: "dip", with: "")
                        .replacingOccurrences(of: "sp", with: "")
                    value = Double(number).map { CGFloat($0) }
                    inside = false
                }
            }
        }
        let lookup = DimensionLookup(target: name)
        let parser = XMLParser(data: data)
        parser.delegate = lookup
        _ = parser.parse()
        if let value = lookup.value {
            lock.lock()
            androidDimensionCache[name] = value
            lock.unlock()
        }
        return lookup.value
    }

    /// Resolve a literal Android color or a @color resource from values/colors.xml.
    public static func androidColor(_ rawValue: String?) -> UIColor? {
        guard let rawValue, !rawValue.isEmpty else { return nil }
        let value: String
        if rawValue.hasPrefix("@color/") {
            let name = String(rawValue.dropFirst(7))
            guard let url = resourceURL(named: "colors.xml", in: "values"),
                  let xml = try? String(contentsOf: url, encoding: .utf8),
                  let data = xml.data(using: .utf8) else { return nil }
            final class ColorLookup: NSObject, XMLParserDelegate {
                let target: String
                var value: String?
                private var inside = false
                private var buffer = ""
                init(target: String) { self.target = target }
                func parser(_ parser: XMLParser, didStartElement elementName: String,
                            namespaceURI: String?, qualifiedName qName: String?,
                            attributes attributesDict: [String: String] = [:]) {
                    if elementName == "color", attributesDict["name"] == target {
                        inside = true
                        buffer = ""
                    }
                }
                func parser(_ parser: XMLParser, foundCharacters string: String) {
                    if inside { buffer += string }
                }
                func parser(_ parser: XMLParser, didEndElement elementName: String,
                            namespaceURI: String?, qualifiedName qName: String?) {
                    if elementName == "color", inside {
                        value = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
                        inside = false
                    }
                }
            }
            let lookup = ColorLookup(target: name)
            let parser = XMLParser(data: data)
            parser.delegate = lookup
            _ = parser.parse()
            guard let resolved = lookup.value else { return nil }
            value = resolved
        } else {
            value = rawValue
        }
        let hex = value.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        guard let number = UInt64(hex, radix: 16) else { return nil }
        switch hex.count {
        case 6:
            return UIColor(red: CGFloat((number >> 16) & 0xff) / 255,
                           green: CGFloat((number >> 8) & 0xff) / 255,
                           blue: CGFloat(number & 0xff) / 255, alpha: 1)
        case 8:
            return UIColor(red: CGFloat((number >> 16) & 0xff) / 255,
                           green: CGFloat((number >> 8) & 0xff) / 255,
                           blue: CGFloat(number & 0xff) / 255,
                           alpha: CGFloat((number >> 24) & 0xff) / 255)
        default:
            return nil
        }
    }

    /// Resolve Android plural resources using the current Russian quantity rules.
    public static func androidPlural(named name: String, quantity: Int) -> String? {
        final class PluralLookup: NSObject, XMLParserDelegate {
            let target: String
            var values: [String: String] = [:]
            private var inside = false
            private var quantityName: String?
            private var buffer = ""
            init(target: String) { self.target = target }
            func parser(_ parser: XMLParser, didStartElement elementName: String,
                        namespaceURI: String?, qualifiedName qName: String?,
                        attributes attributesDict: [String: String] = [:]) {
                if elementName == "plurals", attributesDict["name"] == target { inside = true }
                if inside && elementName == "item" {
                    quantityName = attributesDict["quantity"]
                    buffer = ""
                }
            }
            func parser(_ parser: XMLParser, foundCharacters string: String) {
                if quantityName != nil { buffer += string }
            }
            func parser(_ parser: XMLParser, didEndElement elementName: String,
                        namespaceURI: String?, qualifiedName qName: String?) {
                if elementName == "item", let key = quantityName {
                    values[key] = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
                    quantityName = nil
                }
                if elementName == "plurals", inside { inside = false }
            }
        }
        let languageFolders = ["values-ru", "values"]
        for folder in languageFolders {
            guard let url = resourceURL(named: "strings.xml", in: folder),
                  let data = try? Data(contentsOf: url) else { continue }
            let lookup = PluralLookup(target: name)
            let parser = XMLParser(data: data)
            parser.delegate = lookup
            _ = parser.parse()
            guard !lookup.values.isEmpty else { continue }
            let absolute = abs(quantity)
            let mod100 = absolute % 100
            let mod10 = absolute % 10
            let category: String
            if folder == "values-ru" {
                if mod10 == 1 && mod100 != 11 { category = "one" }
                else if (2...4).contains(mod10) && !(12...14).contains(mod100) { category = "few" }
                else { category = "many" }
            } else {
                category = absolute == 1 ? "one" : "other"
            }
            if let value = lookup.values[category] ?? lookup.values["other"] ?? lookup.values.values.first {
                return value
            }
        }
        return nil
    }

    /// Resolve Android @string references from the bundled Russian resources, then default resources.
    public static func androidString(named name: String) -> String? {
        lock.lock()
        if let cached = androidStringCache[name] { lock.unlock(); return cached }
        lock.unlock()
        final class Lookup: NSObject, XMLParserDelegate {
            let target: String
            var result: String?
            private var collecting = false
            private var buffer = ""
            init(target: String) { self.target = target }
            func parser(_ parser: XMLParser, didStartElement elementName: String,
                        namespaceURI: String?, qualifiedName qName: String?,
                        attributes attributeDict: [String: String] = [:]) {
                if elementName == "string", attributeDict["name"] == target {
                    collecting = true
                    buffer = ""
                }
            }
            func parser(_ parser: XMLParser, foundCharacters string: String) {
                if collecting { buffer += string }
            }
            func parser(_ parser: XMLParser, didEndElement elementName: String,
                        namespaceURI: String?, qualifiedName qName: String?) {
                if elementName == "string", collecting {
                    result = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
                    collecting = false
                }
            }
        }
        for folder in ["values-ru", "values", "values-uk"] {
            guard let url = resourceURL(named: "strings.xml", in: folder),
                  let data = try? Data(contentsOf: url) else { continue }
            let lookup = Lookup(target: name)
            let parser = XMLParser(data: data)
            parser.delegate = lookup
            _ = parser.parse()
            if let value = lookup.result, !value.isEmpty {
                lock.lock()
                androidStringCache[name] = value
                lock.unlock()
                return value
            }
        }
        return nil
    }

    public static func drawable(named filename: String) -> UIImage? {
        lock.lock()
        if let cached = imageCache[filename] { lock.unlock(); return cached }
        lock.unlock()
        guard let url = resourceURL(named: filename),
              let data = try? Data(contentsOf: url),
              let image = UIImage(data: data) else { return nil }
        lock.lock()
        imageCache[filename] = image
        lock.unlock()
        return image
    }

    public static func ninePatch(named filename: String) -> UIImage? {
        lock.lock()
        if let cached = imageCache[filename] { lock.unlock(); return cached }
        lock.unlock()

        for density in densities {
            // XcodeGen may preserve Android density folders or flatten their
            // contents into the app resource bundle. Support both layouts.
            guard let url = resourceURL(named: filename, in: density.folder) ?? resourceURL(named: filename),
                  let data = try? Data(contentsOf: url),
                  let source = UIImage(data: data, scale: density.scale),
                  let cgImage = source.cgImage,
                  cgImage.width > 2, cgImage.height > 2 else { continue }

            let width = cgImage.width
            let height = cgImage.height
            let bytesPerPixel = 4
            let bytesPerRow = width * bytesPerPixel
            var pixels = [UInt8](repeating: 0, count: height * bytesPerRow)
            let rendered = pixels.withUnsafeMutableBytes { buffer -> Bool in
                guard let address = buffer.baseAddress,
                      let context = CGContext(
                        data: address, width: width, height: height, bitsPerComponent: 8,
                        bytesPerRow: bytesPerRow, space: CGColorSpaceCreateDeviceRGB(),
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                      ) else { return false }
                context.translateBy(x: 0, y: CGFloat(height))
                context.scaleBy(x: 1, y: -1)
                context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
                return true
            }
            guard rendered else { continue }

            func isGuidePixel(_ x: Int, _ y: Int) -> Bool {
                let offset = y * bytesPerRow + x * bytesPerPixel
                return pixels[offset] < 24 && pixels[offset + 1] < 24 &&
                    pixels[offset + 2] < 24 && pixels[offset + 3] > 220
            }
            func guideRange(_ points: [(Int, Int)]) -> (Int, Int)? {
                let indexes = points.filter { isGuidePixel($0.0, $0.1) }.map { $0.0 }
                guard let first = indexes.first, let last = indexes.last else { return nil }
                return (first, last)
            }

            let horizontal = guideRange((1..<(width - 1)).map { ($0, 0) })
            let vertical = guideRange((1..<(height - 1)).map { (0, $0) })
            guard let cropped = cgImage.cropping(to: CGRect(x: 1, y: 1, width: width - 2, height: height - 2)) else { continue }

            let pointWidth = CGFloat(width - 2) / density.scale
            let pointHeight = CGFloat(height - 2) / density.scale
            let left = CGFloat(max(0, (horizontal?.0 ?? 1) - 1)) / density.scale
            let right = CGFloat(max(0, (width - 2) - (horizontal?.1 ?? (width - 2)))) / density.scale
            let top = CGFloat(max(0, (vertical?.0 ?? 1) - 1)) / density.scale
            let bottom = CGFloat(max(0, (height - 2) - (vertical?.1 ?? (height - 2)))) / density.scale
            let insets = UIEdgeInsets(
                top: min(top, pointHeight / 2), left: min(left, pointWidth / 2),
                bottom: min(bottom, pointHeight / 2), right: min(right, pointWidth / 2)
            )
            let image = UIImage(cgImage: cropped, scale: density.scale, orientation: .up)
                .resizableImage(withCapInsets: insets, resizingMode: .stretch)
            lock.lock()
            imageCache[filename] = image
            lock.unlock()
            return image
        }
        return nil
    }

    /// Three-dot overflow glyph from Android res/drawable/ic_more_vert.xml.
    public static func overflowIcon(tint: UIColor) -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 24, height: 24))
        return renderer.image { context in
            context.cgContext.setFillColor(tint.cgColor)
            for y: CGFloat in [6, 12, 18] {
                context.cgContext.fillEllipse(in: CGRect(x: 10, y: y - 2, width: 4, height: 4))
            }
        }
    }

    /// Vector paths transcribed from Android ic_program_menu_*.xml resources (48dp viewport).
    public static func spriteTabIcon(named name: String, tint: UIColor) -> UIImage? {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 40))
        return renderer.image { context in
            let cg = context.cgContext
            cg.setStrokeColor(tint.cgColor)
            cg.setFillColor(tint.cgColor)
            switch name {
            case "scripts":
                cg.scaleBy(x: 40.0 / 48.0, y: 40.0 / 48.0)
                let outline = UIBezierPath()
                outline.move(to: CGPoint(x: 27.32, y: 11.595))
                outline.addCurve(to: CGPoint(x: 14.958, y: 9.334), controlPoint1: CGPoint(x: 27.32, y: 11.595), controlPoint2: CGPoint(x: 20.14, y: 9.342))
                outline.addCurve(to: CGPoint(x: 8.031, y: 10.907), controlPoint1: CGPoint(x: 10.562, y: 9.376), controlPoint2: CGPoint(x: 8.031, y: 10.907))
                outline.addLine(to: CGPoint(x: 8, y: 22.74))
                outline.addLine(to: CGPoint(x: 8, y: 37.124))
                outline.addLine(to: CGPoint(x: 12.226, y: 37.124))
                outline.addLine(to: CGPoint(x: 14.038, y: 40))
                outline.addLine(to: CGPoint(x: 21.445, y: 40))
                outline.addLine(to: CGPoint(x: 23.257, y: 37.124))
                outline.addLine(to: CGPoint(x: 40, y: 37.124))
                outline.addLine(to: CGPoint(x: 40, y: 23.099))
                outline.addLine(to: CGPoint(x: 40, y: 11.595))
                outline.close()
                outline.lineWidth = 4
                outline.lineJoinStyle = .miter
                outline.stroke()
                let divider = UIBezierPath()
                divider.move(to: CGPoint(x: 8, y: 24.124))
                divider.addLine(to: CGPoint(x: 12.227, y: 24.124))
                divider.addLine(to: CGPoint(x: 14.038, y: 27))
                divider.addLine(to: CGPoint(x: 21.445, y: 27))
                divider.addLine(to: CGPoint(x: 23.257, y: 24.124))
                divider.addLine(to: CGPoint(x: 40, y: 24.124))
                divider.lineWidth = 4
                divider.stroke()
            case "looks":
                cg.scaleBy(x: 40.0 / 24.0, y: 40.0 / 24.0)
                let eye = UIBezierPath()
                eye.move(to: CGPoint(x: 12, y: 5.105))
                eye.addCurve(to: CGPoint(x: 1.888, y: 12), controlPoint1: CGPoint(x: 7.404, y: 5.105), controlPoint2: CGPoint(x: 3.479, y: 7.964))
                eye.addCurve(to: CGPoint(x: 12, y: 18.895), controlPoint1: CGPoint(x: 3.478, y: 16.036), controlPoint2: CGPoint(x: 7.403, y: 18.895))
                eye.addCurve(to: CGPoint(x: 22.112, y: 12), controlPoint1: CGPoint(x: 16.597, y: 18.895), controlPoint2: CGPoint(x: 20.521, y: 16.036))
                eye.addCurve(to: CGPoint(x: 12, y: 5.105), controlPoint1: CGPoint(x: 20.521, y: 7.964), controlPoint2: CGPoint(x: 16.597, y: 5.105))
                eye.close()
                eye.lineWidth = 1.8
                eye.stroke()
            case "sounds":
                cg.translateBy(x: 2, y: 2)
                cg.scaleBy(x: 36.0 / 24.0, y: 36.0 / 24.0)
                let speaker = UIBezierPath()
                speaker.move(to: CGPoint(x: 3, y: 9))
                speaker.addLine(to: CGPoint(x: 3, y: 15))
                speaker.addLine(to: CGPoint(x: 7, y: 15))
                speaker.addLine(to: CGPoint(x: 12, y: 20))
                speaker.addLine(to: CGPoint(x: 12, y: 4))
                speaker.addLine(to: CGPoint(x: 7, y: 9))
                speaker.close()
                speaker.fill()
                let innerWave = UIBezierPath()
                innerWave.move(to: CGPoint(x: 16.5, y: 12))
                innerWave.addCurve(to: CGPoint(x: 14, y: 7.97), controlPoint1: CGPoint(x: 16.5, y: 10.23), controlPoint2: CGPoint(x: 15.48, y: 8.7))
                innerWave.addLine(to: CGPoint(x: 14, y: 16.02))
                innerWave.addCurve(to: CGPoint(x: 16.5, y: 12), controlPoint1: CGPoint(x: 15.48, y: 15.29), controlPoint2: CGPoint(x: 16.5, y: 13.77))
                innerWave.close()
                innerWave.fill()
                let outerWave = UIBezierPath()
                outerWave.move(to: CGPoint(x: 14, y: 3.23))
                outerWave.addLine(to: CGPoint(x: 14, y: 5.29))
                outerWave.addCurve(to: CGPoint(x: 19, y: 12),
                                   controlPoint1: CGPoint(x: 16.89, y: 6.15),
                                   controlPoint2: CGPoint(x: 19, y: 8.83))
                outerWave.addCurve(to: CGPoint(x: 14, y: 18.71),
                                   controlPoint1: CGPoint(x: 19, y: 15.17),
                                   controlPoint2: CGPoint(x: 16.89, y: 17.85))
                outerWave.addLine(to: CGPoint(x: 14, y: 20.77))
                outerWave.addCurve(to: CGPoint(x: 21, y: 12),
                                   controlPoint1: CGPoint(x: 18.01, y: 19.86),
                                   controlPoint2: CGPoint(x: 21, y: 16.28))
                outerWave.addCurve(to: CGPoint(x: 14, y: 3.23),
                                   controlPoint1: CGPoint(x: 21, y: 7.72),
                                   controlPoint2: CGPoint(x: 18.01, y: 4.14))
                outerWave.close()
                outerWave.fill()
            default:
                break
            }
        }
    }

    /// Category-to-color mapping from Catrobat/Catroid res/values/styles.xml.
    public static func brickTint(for category: String) -> UIColor? {
        guard let color = androidBrickColor(for: category) else { return nil }
        return AndroidLayerListXMLRenderer.categoryColor(color)
    }

    private static func androidBrickColor(for category: String) -> String? {
        switch category {
        case "Движение", "Физика": return "blue"
        case "Образы", "Внешний вид": return "green"
        case "Звук", "Звук и речь": return "violet"
        case "Управление", "Условия": return "lightorange"
        case "Данные", "Тестирование": return "red"
        case "События": return "orange"
        case "Устройство", "Arduino", "Raspberry Pi": return "gold"
        case "Перо": return "darkgreen"
        case "Плоттер": return "winered"
        case "Лазерный резак": return "raspberry"
        case "AR.Drone 2.0", "Jumping Sumo": return "olive"
        case "LEGO NXT", "LEGO EV3": return "yellow"
        case "Вышивка": return "pink"
        case "Phiro": return "cyan"
        case "Chromecast": return "brown"
        case "Ваши блоки": return "darkblue"
        case "Недавно использованные": return "grey"
        default: return nil
        }
    }}

/// Android VectorDrawable pathData subset used by Pocket Code category icons.
/// The source resources use M/L/H/V/C/S/Z commands, including relative forms.
private struct AndroidVectorPathParser {
    private let characters: [Character]
    private var index = 0
    private var current = CGPoint.zero
    private var subpathStart = CGPoint.zero
    private var lastControl = CGPoint.zero
    private var previousCommand: Character = " "

    init(data: String) {
        characters = Array(data)
    }

    mutating func parse() -> UIBezierPath {
        let path = UIBezierPath()
        var command: Character?

        while index < characters.count {
            skipSeparators()
            if index >= characters.count { break }
            if characters[index].isLetter {
                command = characters[index]
                index += 1
            }
            guard let active = command else { index += 1; continue }
            let upper = Character(String(active).uppercased())
            let relative = active.isLowercase

            switch upper {
            case "M":
                guard let point = readPoint(relative: relative) else { command = nil; continue }
                path.move(to: point)
                current = point
                subpathStart = point
                lastControl = point
                previousCommand = "M"
                command = relative ? "l" : "L"
            case "L":
                guard let point = readPoint(relative: relative) else { command = nil; continue }
                path.addLine(to: point)
                current = point
                lastControl = point
                previousCommand = "L"
            case "H":
                guard let value = readNumber() else { command = nil; continue }
                let x = relative ? current.x + value : value
                current = CGPoint(x: x, y: current.y)
                path.addLine(to: current)
                lastControl = current
                previousCommand = "H"
            case "V":
                guard let value = readNumber() else { command = nil; continue }
                let y = relative ? current.y + value : value
                current = CGPoint(x: current.x, y: y)
                path.addLine(to: current)
                lastControl = current
                previousCommand = "V"
            case "Q":
                guard let values = readNumbers(4) else { command = nil; continue }
                let control = resolved(values[0], values[1], relative: relative)
                let end = resolved(values[2], values[3], relative: relative)
                path.addQuadCurve(to: end, controlPoint: control)
                current = end
                lastControl = control
                previousCommand = "Q"
            case "T":
                guard let values = readNumbers(2) else { command = nil; continue }
                let control: CGPoint
                if previousCommand == "Q" || previousCommand == "T" {
                    control = CGPoint(x: 2 * current.x - lastControl.x, y: 2 * current.y - lastControl.y)
                } else {
                    control = current
                }
                let end = resolved(values[0], values[1], relative: relative)
                path.addQuadCurve(to: end, controlPoint: control)
                current = end
                lastControl = control
                previousCommand = "T"
            case "A":
                guard let values = readNumbers(7) else { command = nil; continue }
                let end = resolved(values[5], values[6], relative: relative)
                appendEllipticalArc(to: end, radiusX: values[0], radiusY: values[1],
                                    rotationDegrees: values[2], largeArc: values[3] != 0,
                                    sweep: values[4] != 0, path: path)
                current = end
                lastControl = end
                previousCommand = "A"
            case "C":
                guard let values = readNumbers(6) else { command = nil; continue }
                let p1 = resolved(values[0], values[1], relative: relative)
                let p2 = resolved(values[2], values[3], relative: relative)
                let end = resolved(values[4], values[5], relative: relative)
                path.addCurve(to: end, controlPoint1: p1, controlPoint2: p2)
                current = end
                lastControl = p2
                previousCommand = "C"
            case "S":
                guard let values = readNumbers(4) else { command = nil; continue }
                let p1: CGPoint
                if previousCommand == "C" || previousCommand == "S" {
                    p1 = CGPoint(x: 2 * current.x - lastControl.x, y: 2 * current.y - lastControl.y)
                } else {
                    p1 = current
                }
                let p2 = resolved(values[0], values[1], relative: relative)
                let end = resolved(values[2], values[3], relative: relative)
                path.addCurve(to: end, controlPoint1: p1, controlPoint2: p2)
                current = end
                lastControl = p2
                previousCommand = "S"
            case "Z":
                path.close()
                current = subpathStart
                lastControl = current
                previousCommand = "Z"
                command = nil
            default:
                command = nil
            }
        }
        return path
    }

    private mutating func appendEllipticalArc(to end: CGPoint, radiusX: CGFloat, radiusY: CGFloat,
                                               rotationDegrees: CGFloat, largeArc: Bool, sweep: Bool,
                                               path: UIBezierPath) {
        var rx = abs(radiusX)
        var ry = abs(radiusY)
        let start = current
        guard rx > 0, ry > 0, start != end else {
            path.addLine(to: end)
            return
        }
        let phi = rotationDegrees * .pi / 180
        let cosPhi = cos(phi)
        let sinPhi = sin(phi)
        let dx = (start.x - end.x) / 2
        let dy = (start.y - end.y) / 2
        let xPrime = cosPhi * dx + sinPhi * dy
        let yPrime = -sinPhi * dx + cosPhi * dy
        let radiiScale = (xPrime * xPrime) / (rx * rx) + (yPrime * yPrime) / (ry * ry)
        if radiiScale > 1 {
            let scale = sqrt(radiiScale)
            rx *= scale
            ry *= scale
        }
        let rx2 = rx * rx
        let ry2 = ry * ry
        let numerator = max(0, rx2 * ry2 - rx2 * yPrime * yPrime - ry2 * xPrime * xPrime)
        let denominator = max(0.000001, rx2 * yPrime * yPrime + ry2 * xPrime * xPrime)
        let sign: CGFloat = largeArc == sweep ? -1 : 1
        let factor = sign * sqrt(numerator / denominator)
        let centerPrimeX = factor * (rx * yPrime / ry)
        let centerPrimeY = factor * (-ry * xPrime / rx)
        let center = CGPoint(
            x: cosPhi * centerPrimeX - sinPhi * centerPrimeY + (start.x + end.x) / 2,
            y: sinPhi * centerPrimeX + cosPhi * centerPrimeY + (start.y + end.y) / 2
        )
        func angle(_ ux: CGFloat, _ uy: CGFloat, _ vx: CGFloat, _ vy: CGFloat) -> CGFloat {
            let dot = ux * vx + uy * vy
            let length = max(0.000001, sqrt((ux * ux + uy * uy) * (vx * vx + vy * vy)))
            let cross = ux * vy - uy * vx
            return (cross < 0 ? -1 : 1) * acos(max(-1, min(1, dot / length)))
        }
        let ux = (xPrime - centerPrimeX) / rx
        let uy = (yPrime - centerPrimeY) / ry
        let vx = (-xPrime - centerPrimeX) / rx
        let vy = (-yPrime - centerPrimeY) / ry
        let startAngle = atan2(uy, ux)
        var delta = angle(ux, uy, vx, vy)
        if !sweep && delta > 0 { delta -= 2 * .pi }
        if sweep && delta < 0 { delta += 2 * .pi }
        let segments = max(1, Int(ceil(abs(delta) / (.pi / 2))))
        let step = delta / CGFloat(segments)
        func point(_ theta: CGFloat) -> CGPoint {
            CGPoint(x: center.x + rx * cosPhi * cos(theta) - ry * sinPhi * sin(theta),
                    y: center.y + rx * sinPhi * cos(theta) + ry * cosPhi * sin(theta))
        }
        func derivative(_ theta: CGFloat) -> CGPoint {
            CGPoint(x: -rx * cosPhi * sin(theta) - ry * sinPhi * cos(theta),
                    y: -rx * sinPhi * sin(theta) + ry * cosPhi * cos(theta))
        }
        for segment in 0..<segments {
            let a0 = startAngle + CGFloat(segment) * step
            let a1 = a0 + step
            let p0 = point(a0)
            let p1 = point(a1)
            let d0 = derivative(a0)
            let d1 = derivative(a1)
            let controlFactor = 4.0 / 3.0 * tan((a1 - a0) / 4)
            let c1 = CGPoint(x: p0.x + controlFactor * d0.x, y: p0.y + controlFactor * d0.y)
            let c2 = CGPoint(x: p1.x - controlFactor * d1.x, y: p1.y - controlFactor * d1.y)
            path.addCurve(to: segment == segments - 1 ? end : p1,
                          controlPoint1: c1, controlPoint2: c2)
        }
    }

    private mutating func resolved(_ x: CGFloat, _ y: CGFloat, relative: Bool) -> CGPoint {
        relative ? CGPoint(x: current.x + x, y: current.y + y) : CGPoint(x: x, y: y)
    }

    private mutating func readPoint(relative: Bool) -> CGPoint? {
        guard let values = readNumbers(2) else { return nil }
        return resolved(values[0], values[1], relative: relative)
    }

    private mutating func readNumbers(_ count: Int) -> [CGFloat]? {
        var values: [CGFloat] = []
        for _ in 0..<count {
            guard let value = readNumber() else { return nil }
            values.append(value)
        }
        return values
    }

    private mutating func readNumber() -> CGFloat? {
        skipSeparators()
        guard index < characters.count else { return nil }
        let start = index
        if characters[index] == "+" || characters[index] == "-" { index += 1 }
        var hasDigits = false
        while index < characters.count && characters[index].isNumber {
            hasDigits = true
            index += 1
        }
        if index < characters.count && characters[index] == "." {
            index += 1
            while index < characters.count && characters[index].isNumber {
                hasDigits = true
                index += 1
            }
        }
        if index < characters.count && (characters[index] == "e" || characters[index] == "E") {
            index += 1
            if index < characters.count && (characters[index] == "+" || characters[index] == "-") { index += 1 }
            while index < characters.count && characters[index].isNumber { index += 1 }
        }
        guard hasDigits else { return nil }
        return Double(String(characters[start..<index])).map { CGFloat($0) }
    }

    private mutating func skipSeparators() {
        while index < characters.count && (characters[index].isWhitespace || characters[index] == ",") {
            index += 1
        }
    }
}


private final class AndroidDrawableXMLNode {
    let name: String
    let attributes: [String: String]
    var children: [AndroidDrawableXMLNode] = []
    init(name: String, attributes: [String: String]) { self.name = name; self.attributes = attributes }
}

private final class AndroidDrawableXMLTree: NSObject, XMLParserDelegate {
    var root: AndroidDrawableXMLNode?
    private var stack: [AndroidDrawableXMLNode] = []
    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        let node = AndroidDrawableXMLNode(name: elementName, attributes: attributeDict)
        if let parent = stack.last { parent.children.append(node) } else { root = node }
        stack.append(node)
    }
    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        if !stack.isEmpty { stack.removeLast() }
    }
}

private enum AndroidLayerListXMLRenderer {
    private static let androidNamespace = "{http://schemas.android.com/apk/res/android}"

    private static func attribute(_ name: String, in node: AndroidDrawableXMLNode) -> String? {
        node.attributes[androidNamespace + name] ?? node.attributes["android:" + name] ?? node.attributes[name]
    }

    static func render(xml: String, height: Int, fallbackColor: String) -> UIImage? {
        let delegate = AndroidDrawableXMLTree()
        let parser = XMLParser(data: Data(xml.utf8))
        parser.delegate = delegate
        guard parser.parse(), let root = delegate.root else { return nil }
        let canvasSize = CGSize(width: 350, height: [72, 96, 120][height - 1])
        let renderer = UIGraphicsImageRenderer(size: canvasSize)
        return renderer.image { output in
            let context = output.cgContext
            context.clear(CGRect(origin: .zero, size: canvasSize))
            let items = root.name == "layer-list" ? root.children.filter { $0.name == "item" } : [root]
            for item in items {
                guard let vector = item.children.first(where: { $0.name == "vector" }) else { continue }
                let left = dimension(attribute("left", in: item)) ?? 0
                let right = dimension(attribute("right", in: item)) ?? 0
                let top = dimension(attribute("top", in: item)) ?? 0
                let bottom = dimension(attribute("bottom", in: item)) ?? 0
                let available = CGRect(x: left, y: top,
                                       width: max(1, canvasSize.width - left - right),
                                       height: max(1, canvasSize.height - top - bottom))
                let gravity = attribute("gravity", in: item) ?? ""
                let intrinsicWidth = dimension(attribute("width", in: vector)) ?? available.width
                let intrinsicHeight = dimension(attribute("height", in: vector)) ?? available.height
                let fillsWidth = gravity.contains("left") && gravity.contains("right")
                let fillsHeight = gravity.contains("top") && gravity.contains("bottom")
                let width = min(available.width, fillsWidth ? available.width : intrinsicWidth)
                let itemHeight = min(available.height, fillsHeight ? available.height : intrinsicHeight)
                let x: CGFloat = gravity.contains("right") && !gravity.contains("left")
                    ? available.maxX - width
                    : (gravity.contains("center_horizontal") ? available.midX - width / 2 : available.minX)
                let y: CGFloat = gravity.contains("bottom") && !gravity.contains("top")
                    ? available.maxY - itemHeight
                    : ((gravity.contains("center_vertical") || (gravity.contains("center") && !gravity.contains("top") && !gravity.contains("bottom")))
                        ? available.midY - itemHeight / 2 : available.minY)
                drawVector(vector, in: CGRect(x: x, y: y, width: width, height: itemHeight),
                           fallbackColor: fallbackColor, context: context)
            }
        }
    }

    private static func dimension(_ value: String?) -> CGFloat? {
        guard let value else { return nil }
        let number = value.replacingOccurrences(of: "dp", with: "").replacingOccurrences(of: "dip", with: "")
        return Double(number).map { CGFloat($0) }
    }

    private static func drawVector(_ vector: AndroidDrawableXMLNode, in rect: CGRect,
                                   fallbackColor: String, context: CGContext) {
        let viewportWidth = Double(attribute("viewportWidth", in: vector) ?? "") ?? 0
        let viewportHeight = Double(attribute("viewportHeight", in: vector) ?? "") ?? 0
        guard viewportWidth > 0, viewportHeight > 0 else { return }
        context.saveGState()
        context.translateBy(x: rect.minX, y: rect.minY)
        context.scaleBy(x: rect.width / CGFloat(viewportWidth), y: rect.height / CGFloat(viewportHeight))
        let alpha = CGFloat(Double(attribute("alpha", in: vector) ?? "1") ?? 1)
        context.setAlpha(max(0, min(1, alpha)))
        drawNodes(vector.children, fallbackColor: fallbackColor, context: context)
        context.restoreGState()
    }

    private static func drawNodes(_ nodes: [AndroidDrawableXMLNode], fallbackColor: String, context: CGContext) {
        for node in nodes {
            if node.name == "path" {
                guard let data = attribute("pathData", in: node) else { continue }
                var parser = AndroidVectorPathParser(data: data)
                let path = parser.parse()
                let fillAlpha = CGFloat(Double(attribute("fillAlpha", in: node) ?? "1") ?? 1)
                let strokeAlpha = CGFloat(Double(attribute("strokeAlpha", in: node) ?? "1") ?? 1)
                let fillColor = colorFromAndroid(attribute("fillColor", in: node), fallback: fallbackColor)
                    .withAlphaComponent(max(0, min(1, fillAlpha)))
                let strokeValue = attribute("strokeColor", in: node)
                let strokeWidth = CGFloat(Double(attribute("strokeWidth", in: node) ?? "0") ?? 0)
                context.addPath(path.cgPath)
                context.setFillColor(fillColor.cgColor)
                if let strokeValue, strokeWidth > 0 {
                    context.setStrokeColor(colorFromAndroid(strokeValue, fallback: fallbackColor)
                        .withAlphaComponent(max(0, min(1, strokeAlpha))).cgColor)
                    context.setLineWidth(strokeWidth)
                    switch attribute("strokeLineCap", in: node) {
                    case "round": context.setLineCap(.round)
                    case "square": context.setLineCap(.square)
                    default: context.setLineCap(.butt)
                    }
                    switch attribute("strokeLineJoin", in: node) {
                    case "round": context.setLineJoin(.round)
                    case "bevel": context.setLineJoin(.bevel)
                    default: context.setLineJoin(.miter)
                    }
                    context.drawPath(using: .fillStroke)
                } else {
                    context.drawPath(using: .fill)
                }
            } else if node.name == "group" {
                context.saveGState()
                let pivotX = CGFloat(Double(attribute("pivotX", in: node) ?? "0") ?? 0)
                let pivotY = CGFloat(Double(attribute("pivotY", in: node) ?? "0") ?? 0)
                let rotation = CGFloat(Double(attribute("rotation", in: node) ?? "0") ?? 0) * .pi / 180
                let scaleX = CGFloat(Double(attribute("scaleX", in: node) ?? "1") ?? 1)
                let scaleY = CGFloat(Double(attribute("scaleY", in: node) ?? "1") ?? 1)
                let translateX = CGFloat(Double(attribute("translateX", in: node) ?? "0") ?? 0)
                let translateY = CGFloat(Double(attribute("translateY", in: node) ?? "0") ?? 0)
                context.translateBy(x: pivotX + translateX, y: pivotY + translateY)
                context.rotate(by: rotation)
                context.scaleBy(x: scaleX, y: scaleY)
                context.translateBy(x: -pivotX, y: -pivotY)
                if let clip = node.children.first(where: { $0.name == "clip-path" }),
                   let data = attribute("pathData", in: clip) {
                    var parser = AndroidVectorPathParser(data: data)
                    context.addPath(parser.parse().cgPath)
                    context.clip()
                }
                drawNodes(node.children.filter { $0.name != "clip-path" }, fallbackColor: fallbackColor, context: context)
                context.restoreGState()
            }
        }
    }

    private static func colorFromAndroid(_ value: String?, fallback: String) -> UIColor {
        guard let value else { return categoryColor(fallback) }
        if value.hasPrefix("@color/") {
            return categoryColor(String(value.dropFirst(7)).replacingOccurrences(of: "brick_color_", with: ""))
        }
        let hex = value.replacingOccurrences(of: "#", with: "")
        guard let number = UInt64(hex, radix: 16) else { return categoryColor(fallback) }
        if hex.count == 8 {
            return UIColor(red: CGFloat((number >> 16) & 255) / 255,
                           green: CGFloat((number >> 8) & 255) / 255,
                           blue: CGFloat(number & 255) / 255,
                           alpha: CGFloat((number >> 24) & 255) / 255)
        }
        if hex.count == 6 {
            return UIColor(red: CGFloat((number >> 16) & 255) / 255,
                           green: CGFloat((number >> 8) & 255) / 255,
                           blue: CGFloat(number & 255) / 255, alpha: 1)
        }
        if hex.count == 3 {
            return UIColor(red: CGFloat((number >> 8) & 15) / 15,
                           green: CGFloat((number >> 4) & 15) / 15,
                           blue: CGFloat(number & 15) / 15, alpha: 1)
        }
        return categoryColor(fallback)
    }

    static func categoryColor(_ name: String) -> UIColor {
        let values: [String: UInt32] = [
            "blue": 0x408ac5, "green": 0x6b9c49, "violet": 0x8f4cba,
            "lightorange": 0xf99761, "red": 0xf24e50, "orange": 0xcf5717,
            "gold": 0x95750c, "darkgreen": 0x305716, "winered": 0x910d06,
            "raspberry": 0xaa274e, "olive": 0xaea626, "yellow": 0xfccb41,
            "pink": 0xcf7aa6, "cyan": 0x26a6ae, "brown": 0x866a4e,
            "darkblue": 0x395cab, "white": 0xffffff
        ]
        let value = values[name] ?? 0x408ac5
        return UIColor(red: CGFloat((value >> 16) & 255) / 255,
                       green: CGFloat((value >> 8) & 255) / 255,
                       blue: CGFloat(value & 255) / 255, alpha: 1)
    }
}
