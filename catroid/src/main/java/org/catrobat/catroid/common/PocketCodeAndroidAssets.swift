import UIKit
import CoreGraphics

/// Loads the original Pocket Code Android drawable resources already bundled by project.yml.
/// Nine-patch files are decoded with their one-pixel guide border removed and their stretch
/// regions translated into UIImage cap insets, so UIKit stretches them like Android does.
public enum PocketCodeAndroidAssets {
    private static let lock = NSLock()
    private static var imageCache: [String: UIImage] = [:]
    private static let densities: [(folder: String, scale: CGFloat)] = [
        ("drawable-xhdpi", 2),
        ("drawable-hdpi", 1.5),
        ("drawable-mdpi", 1),
        ("drawable-xxhdpi", 3),
        ("drawable-xxxhdpi", 4)
    ]

    public static func brickBackground(for category: String) -> UIImage? {
        guard let color = androidBrickColor(for: category) else { return nil }
        return ninePatch(named: "brick_1h_\(color).9.png")
    }

    public static func categoryBackground(for category: String) -> UIImage? {
        guard let color = androidBrickColor(for: category) else { return nil }
        return drawable(named: "brick_categories_\(color).xml")
    }

    public static func drawable(named filename: String) -> UIImage? {
        lock.lock()
        if let cached = imageCache[filename] {
            lock.unlock()
            return cached
        }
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
        if let cached = imageCache[filename] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        for density in densities {
            guard let url = Bundle.main.resourceURL?.appendingPathComponent("catroid/src/main/res/\(density.folder)/\(filename)"),
                  let data = try? Data(contentsOf: url),
                  let source = UIImage(data: data, scale: density.scale),
                  let cgImage = source.cgImage,
                  cgImage.width > 2, cgImage.height > 2 else { continue }

            let width = cgImage.width
            let height = cgImage.height
            let bytesPerPixel = 4
            let bytesPerRow = width * bytesPerPixel
            var pixels = [UInt8](repeating: 0, count: height * bytesPerRow)
            guard let context = CGContext(
                data: &pixels,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: bytesPerRow,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { continue }
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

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
            let crop = CGRect(x: 1, y: 1, width: width - 2, height: height - 2)
            guard let cropped = cgImage.cropping(to: crop) else { continue }

            let pointWidth = CGFloat(width - 2) / density.scale
            let pointHeight = CGFloat(height - 2) / density.scale
            let left = CGFloat(max(0, (horizontal?.0 ?? 1) - 1)) / density.scale
            let right = CGFloat(max(0, width - (horizontal?.1 ?? (width - 2)))) / density.scale
            let top = CGFloat(max(0, (vertical?.0 ?? 1) - 1)) / density.scale
            let bottom = CGFloat(max(0, height - (vertical?.1 ?? (height - 2)))) / density.scale
            let safeInsets = UIEdgeInsets(
                top: min(top, pointHeight / 2),
                left: min(left, pointWidth / 2),
                bottom: min(bottom, pointHeight / 2),
                right: min(right, pointWidth / 2)
            )
            let image = UIImage(cgImage: cropped, scale: density.scale, orientation: .up)
                .resizableImage(withCapInsets: safeInsets, resizingMode: .stretch)

            lock.lock()
            imageCache[filename] = image
            lock.unlock()
            return image
        }
        return nil
    }

    private static func resourceURL(named filename: String) -> URL? {
        guard let root = Bundle.main.resourceURL else { return nil }
        let folders = ["drawable-nodpi", "drawable", "drawable-xhdpi", "drawable-hdpi", "drawable-mdpi"]
        for folder in folders {
            let url = root.appendingPathComponent("catroid/src/main/res/\(folder)/\(filename)")
            if FileManager.default.fileExists(atPath: url.path) { return url }
        }
        return nil
    }

    /// Exact color families from Catrobat/Catroid's BrickCategory styles.xml.
    private static func androidBrickColor(for category: String) -> String? {
        switch category {
        case "Движение": return "blue"
        case "Внешний вид", "Образ": return "green"
        case "Звук и речь", "Звук": return "violet"
        case "Управление", "Условия": return "lightorange"
        case "Данные", "Переменные": return "red"
        case "События": return "orange"
        case "Устройство": return "gold"
        case "Перо": return "darkgreen"
        case "Графики", "Плоттер": return "winered"
        case "Лазер": return "raspberry"
        case "Дрон": return "olive"
        case "LEGO", "LEGO NXT", "LEGO EV3": return "yellow"
        case "Вышивка": return "pink"
        case "Phiro": return "cyan"
        case "Chromecast": return "brown"
        case "Мои блоки": return "darkblue"
        default: return nil
        }
    }
}
