import CoreGraphics
import ImageIO
import PDFKit
import UniformTypeIdentifiers

enum Shrink {
    struct Result {
        let url: URL
        let bytes: Int
        /// True when a PDF had to be turned into pictures of its pages, so its text can no longer be selected.
        var textLost = false
    }

    enum Failure: Error { case unreadable, alreadySmall, cannotReach, locked, animated, cannotSave }

    /// Writes a smaller copy next to the original, never over it.
    static func file(_ url: URL, under limit: Int) throws -> Result {
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize else { throw Failure.unreadable }
        if size <= limit { throw Failure.alreadySmall }
        if url.pathExtension.lowercased() == "pdf" { return try pdf(url, under: limit) }
        let data = try image(url, under: limit)
        return try save(data, for: url, extension: "jpg")
    }

    private static func save(_ data: Data, for original: URL, extension ext: String) throws -> Result {
        let folder = original.deletingLastPathComponent()
        let base = original.deletingPathExtension().lastPathComponent + "-small"
        var target = folder.appendingPathComponent("\(base).\(ext)")
        var index = 2
        while FileManager.default.fileExists(atPath: target.path) {
            target = folder.appendingPathComponent("\(base)-\(index).\(ext)")
            index += 1
        }
        do { try data.write(to: target, options: .withoutOverwriting) } catch { throw Failure.cannotSave }
        return Result(url: target, bytes: data.count)
    }

    // MARK: Images

    static func jpeg(_ image: CGImage, quality: Double) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(destination, image,
                                   [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }

    /// Decodes at most `side` pixels wide or tall, upright, on a white background (JPEG has no transparency).
    private static func load(_ source: CGImageSource, side: Int) -> CGImage? {
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                        kCGImageSourceCreateThumbnailWithTransform: true,
                                        kCGImageSourceThumbnailMaxPixelSize: side]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return nil }
        let frame = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(frame)
        context.draw(image, in: frame)
        return context.makeImage()
    }

    /// Keeps as many pixels as possible: best quality at this size first, then a smaller size.
    private static func image(_ url: URL, under limit: Int) throws -> Data {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int
        else { throw Failure.unreadable }
        // A JPEG would keep only the first frame.
        if CGImageSourceGetType(source) as String? == UTType.gif.identifier, CGImageSourceGetCount(source) > 1 {
            throw Failure.animated
        }
        var side = max(width, height)
        while side >= 600 {
            guard let picture = load(source, side: side) else { throw Failure.unreadable }
            var low = 0.5, high = 0.92, best: Data?
            if let smallest = jpeg(picture, quality: low), smallest.count <= limit {
                best = smallest
                for _ in 0 ..< 6 {
                    let middle = (low + high) / 2
                    if let data = jpeg(picture, quality: middle), data.count <= limit {
                        best = data
                        low = middle
                    } else {
                        high = middle
                    }
                }
            }
            if let best { return best }
            side = side * 4 / 5
        }
        throw Failure.cannotReach
    }

    // MARK: PDF

    private static func pdf(_ url: URL, under limit: Int) throws -> Result {
        guard let document = PDFDocument(url: url), document.pageCount > 0 else { throw Failure.unreadable }
        if document.isLocked { throw Failure.locked }
        // First try: recompress the pictures inside and keep the text selectable.
        let temporary = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).pdf")
        defer { try? FileManager.default.removeItem(at: temporary) }
        if document.write(to: temporary, withOptions: [.saveImagesAsJPEGOption: true,
                                                       .optimizeImagesForScreenOption: true]),
           let data = try? Data(contentsOf: temporary), data.count <= limit {
            return try save(data, for: url, extension: "pdf")
        }
        // Last resort: every page becomes a JPEG, at falling resolution until it fits.
        for (dpi, quality) in [(150.0, 0.7), (120, 0.65), (100, 0.6), (85, 0.55), (72, 0.5)] {
            if let data = rasterised(document, dpi: dpi, quality: quality, limit: limit) {
                var result = try save(data, for: url, extension: "pdf")
                result.textLost = true
                return result
            }
        }
        throw Failure.cannotReach
    }

    private static func rasterised(_ document: PDFDocument, dpi: Double, quality: Double, limit: Int) -> Data? {
        let output = NSMutableData()
        guard let consumer = CGDataConsumer(data: output),
              let pdf = CGContext(consumer: consumer, mediaBox: nil, nil) else { return nil }
        var total = 0
        for index in 0 ..< document.pageCount {
            let fits: Bool = autoreleasepool {
                guard let page = document.page(at: index) else { return false }
                // What a viewer shows. The rest of the page was cropped away on purpose.
                var size = page.bounds(for: .cropBox).size
                if page.rotation % 180 != 0 { size = CGSize(width: size.height, height: size.width) }
                let scale = dpi / 72
                guard let context = CGContext(data: nil, width: max(1, Int(size.width * scale)),
                                              height: max(1, Int(size.height * scale)), bitsPerComponent: 8,
                                              bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                              bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
                context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
                context.fill(CGRect(x: 0, y: 0, width: context.width, height: context.height))
                context.scaleBy(x: scale, y: scale)
                page.draw(with: .cropBox, to: context)
                guard let picture = context.makeImage(), let data = jpeg(picture, quality: quality),
                      let provider = CGDataProvider(data: data as CFData),
                      let compressed = CGImage(jpegDataProviderSource: provider, decode: nil,
                                               shouldInterpolate: true, intent: .defaultIntent) else { return false }
                total += data.count
                var box = CGRect(origin: .zero, size: size)
                pdf.beginPage(mediaBox: &box)
                pdf.draw(compressed, in: box)
                pdf.endPage()
                return total <= limit
            }
            if !fits { return nil }
        }
        pdf.closePDF()
        return output.length <= limit ? output as Data : nil
    }
}
