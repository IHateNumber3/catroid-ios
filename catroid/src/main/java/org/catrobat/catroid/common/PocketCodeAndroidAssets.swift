import UIKit
import CoreGraphics

/// Loads original Pocket Code Android drawables bundled by the XcodeGen resource target.
/// Android nine-patch guide pixels are removed and translated into UIKit stretch insets.
public enum PocketCodeAndroidAssets {
    private static let lock = NSLock()
    private static var imageCache: [String: UIImage] = [:]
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

    /// Raster form of Android res/drawable/brick_categories_*.xml vector backgrounds.
    public static func categoryBackground(for category: String) -> UIImage? {
        guard let hex = androidCategoryHex(for: category) else { return nil }
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 348, height: 90))
        return renderer.image { context in
            let cg = context.cgContext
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
        case "Движение": return 0x408ac5
        case "Внешний вид", "Образ": return 0x6b9c49
        case "Звук и речь", "Звук": return 0x8f4cba
        case "Управление", "Условия": return 0xf99761
        case "Данные", "Переменные": return 0xf24e50
        case "События", "Дополнительные события": return 0xcf5717
        case "Устройство", "Роботы и устройства", "Камера и сенсоры", "Физика": return 0x95750c
        case "Внешний вид и сцены": return 0x6b9c49
        case "Движение и физика": return 0x408ac5
        case "Данные и пользовательские блоки", "Данные и файлы": return 0xf24e50
        case "Текст и речь", "Звук и музыка": return 0x8f4cba
        case "Эффекты и частицы": return 0x6b9c49
        case "Роботы, плоттеры и вышивка": return 0x95750c
        case "Управление скриптами": return 0xf99761
        case "Перо": return 0x305716
        case "Графики", "Плоттер": return 0x910d06
        case "Лазер": return 0xaa274e
        case "Дрон": return 0xaea626
        case "LEGO", "LEGO NXT", "LEGO EV3": return 0xfccb41
        case "Вышивка": return 0xcf7aa6
        case "Phiro", "Bluetooth": return 0x26a6ae
        case "Chromecast", "Cast": return 0x866a4e
        case "Мои блоки", "Userbrick": return 0x395cab
        case "Недавно использованные", "Recently Used": return 0xaaaaaa
        default: return nil
        }
    }

    public static func brickBackground(for category: String, height: Int = 1) -> UIImage? {
        guard (1...3).contains(height) else { return nil }
        if category == "Управление" || category == "Условия" || category == "Управление скриптами" {
            return controlBrickBackground(height: min(height, 2))
        }
        guard let color = androidBrickColor(for: category) else { return nil }
        let candidates = height == 3 ? [3, 2, 1] : (height == 2 ? [2, 1] : [1])
        for candidate in candidates {
            if let image = ninePatch(named: "brick_\(candidate)h_\(color).9.png") { return image }
        }
        return nil
    }

    public static func controlBrickBackground(height: Int) -> UIImage? {
        guard (1...2).contains(height) else { return nil }
        return ninePatch(named: "brick_control_\(height)h.9.png")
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
            guard let url = resourceURL(named: filename, in: density.folder),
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
                eye.fill()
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
    private static func androidBrickColor(for category: String) -> String? {
        switch category {
        case "Движение": return "blue"
        case "Внешний вид", "Образ": return "green"
        case "Звук и речь", "Звук": return "violet"
        case "Управление", "Условия": return "lightorange"
        case "Данные", "Переменные": return "red"
        case "События", "Дополнительные события": return "orange"
        case "Устройство", "Роботы и устройства", "Камера и сенсоры", "Физика": return "gold"
        case "Внешний вид и сцены": return "green"
        case "Движение и физика": return "blue"
        case "Данные и пользовательские блоки", "Данные и файлы": return "red"
        case "Текст и речь", "Звук и музыка": return "violet"
        case "Эффекты и частицы": return "green"
        case "Роботы, плоттеры и вышивка": return "gold"
        case "Управление скриптами": return "lightorange"
        case "Перо": return "darkgreen"
        case "Графики", "Плоттер": return "winered"
        case "Лазер": return "raspberry"
        case "Дрон": return "olive"
        case "LEGO", "LEGO NXT", "LEGO EV3": return "yellow"
        case "Вышивка": return "pink"
        case "Phiro", "Bluetooth": return "cyan"
        case "Chromecast", "Cast": return "brown"
        case "Мои блоки", "Userbrick": return "darkblue"
        case "Недавно использованные", "Recently Used": return "grey"
        default: return nil
        }
    }
}
