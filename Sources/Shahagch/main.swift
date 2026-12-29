import AppKit
import ImageIO
import PDFKit
import UniformTypeIdentifiers

/// Random pixels: the worst case for any compressor.
func noise(_ width: Int, _ height: Int) -> CGImage {
    var pixels = [UInt8](repeating: 0, count: width * height * 4)
    arc4random_buf(&pixels, pixels.count)
    let context = CGContext(data: &pixels, width: width, height: height, bitsPerComponent: 8,
                            bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    return context.makeImage()!
}

func selftest() {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("shahagch-\(UUID().uuidString)")
    try! FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    var failed = false
    func check(_ ok: Bool, _ name: String) {
        print(ok ? "PASS" : "FAIL", name)
        if !ok { failed = true }
    }
    let limit = 1_000_000

    let png = folder.appendingPathComponent("noise.png")
    let destination = CGImageDestinationCreateWithURL(png as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, noise(2400, 1600), nil)
    CGImageDestinationFinalize(destination)
    let original = try! Data(contentsOf: png)
    let small = try? Shrink.file(png, under: limit)
    check(small.map { $0.bytes <= limit && NSImage(contentsOf: $0.url) != nil } == true, "image fits and decodes")
    check((try? Data(contentsOf: png)) == original, "original untouched")
    let second = try? Shrink.file(png, under: limit)
    check(second != nil && second?.url != small?.url, "does not overwrite an earlier result")

    let scan = folder.appendingPathComponent("scan.pdf")
    var box = CGRect(x: 0, y: 0, width: 595, height: 842)
    let pdf = CGContext(scan as CFURL, mediaBox: &box, nil)!
    for _ in 0 ..< 3 {
        pdf.beginPDFPage(nil)
        pdf.draw(noise(1240, 1754), in: box)
        pdf.endPDFPage()
    }
    pdf.closePDF()
    let scanned = try? Shrink.file(scan, under: limit)
    check(scanned.map { $0.bytes <= limit && PDFDocument(url: $0.url)?.pageCount == 3 } == true,
          "scanned PDF fits with all pages")

    // A red square in the lower left corner of the visible part, so a shifted or turned page shows.
    let marked = folder.appendingPathComponent("marked.pdf")
    let pages = CGContext(marked as CFURL, mediaBox: &box, nil)!
    for _ in 0 ..< 2 {
        pages.beginPDFPage(nil)
        pages.draw(noise(1240, 1754), in: box)
        pages.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        pages.fill(CGRect(x: 100, y: 200, width: 300, height: 400))
        pages.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        pages.fill(CGRect(x: 100, y: 200, width: 60, height: 60))
        pages.endPDFPage()
    }
    pages.closePDF()
    let cropped = folder.appendingPathComponent("cropped.pdf")
    let document = PDFDocument(url: marked)!
    for index in 0 ..< 2 { document.page(at: index)!.setBounds(CGRect(x: 100, y: 200, width: 300, height: 400), for: .cropBox) }
    document.page(at: 1)!.rotation = 90
    document.write(to: cropped)
    let result = try? Shrink.file(cropped, under: limit), kept = result.flatMap { PDFDocument(url: $0.url) }
    /// The four corners as a viewer shows them, R for red and w for white: top left, top right, bottom left, bottom right.
    func corners(_ index: Int) -> String {
        guard let page = kept?.page(at: index) else { return "none" }
        let size = page.bounds(for: .cropBox).size
        let picture = NSBitmapImageRep(data: page.thumbnail(of: size, for: .cropBox).tiffRepresentation!)!
        let right = picture.pixelsWide - 20, bottom = picture.pixelsHigh - 20
        return "\(Int(size.width))x\(Int(size.height)) " + [(20, 20), (right, 20), (20, bottom), (right, bottom)].map {
            let c = picture.colorAt(x: $0.0, y: $0.1)!.usingColorSpace(.sRGB)!
            return c.redComponent > 0.8 && c.greenComponent < 0.4 ? "R" : c.greenComponent > 0.9 ? "w" : "?"
        }.joined()
    }
    check(result?.textLost == true, "cropped pages were redrawn")
    check(corners(0) == "300x400 wwRw", "cropped page keeps its visible part: \(corners(0))")
    check(corners(1) == "400x300 Rwww", "cropped and turned page too: \(corners(1))")

    let gif = folder.appendingPathComponent("moving.gif")
    let frames = CGImageDestinationCreateWithURL(gif as CFURL, UTType.gif.identifier as CFString, 2, nil)!
    for _ in 0 ..< 2 { CGImageDestinationAddImage(frames, noise(1200, 1200), nil) }
    CGImageDestinationFinalize(frames)
    do { _ = try Shrink.file(gif, under: limit); check(false, "animated GIF refused") }
    catch { check(error as? Shrink.Failure == .animated, "animated GIF refused") }

    let broken = folder.appendingPathComponent("broken.pdf")
    try! Data(repeating: 7, count: limit + 1).write(to: broken)
    do { _ = try Shrink.file(broken, under: limit); check(false, "broken file rejected") }
    catch { check(error as? Shrink.Failure == .unreadable, "broken file rejected") }

    let tiny = folder.appendingPathComponent("tiny.jpg")
    try! Data([1, 2, 3]).write(to: tiny)
    do { _ = try Shrink.file(tiny, under: limit); check(false, "small file left alone") }
    catch { check(error as? Shrink.Failure == .alreadySmall, "small file left alone") }

    try? FileManager.default.removeItem(at: folder)
    exit(failed ? 1 : 0)
}

let arguments = CommandLine.arguments
if arguments.contains("--selftest") {
    selftest()
} else if let flag = arguments.firstIndex(of: "--snapshot"), arguments.count > flag + 1 {
    MainActor.assumeIsolated { snapshot(to: arguments[flag + 1]) }
} else {
    ShahagchApp.main()
}
