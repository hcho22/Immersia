// Joins, cuts and compares pictures with what every Mac has, since the Macs this project is worked on have neither
// Pillow nor ImageMagick and their ffmpeg cannot draw text.
//
//     swift Scripts/pictures.swift join <out.png> [--gap 24] [--columns 2] [--labels "Before|After"] <picture>...
//     swift Scripts/pictures.swift cut <out.png> <left> <top> <width> <height> <picture>
//     swift Scripts/pictures.swift compare <picture> <picture>
//
// Every length is in the pictures' own pixels, counted from the top left.
import CoreText
import Foundation
import ImageIO

func stop(_ why: String) -> Never {
    FileHandle.standardError.write(Data("pictures: \(why)\n".utf8))
    exit(2)
}

let usage = """
usage: swift Scripts/pictures.swift join <out.png> [--gap 24] [--columns 2] [--labels "Before|After"] <picture>...
       swift Scripts/pictures.swift cut <out.png> <left> <top> <width> <height> <picture>
       swift Scripts/pictures.swift compare <picture> <picture>
"""
let space = CGColorSpace(name: CGColorSpace.sRGB)!

func read(_ path: String) -> CGImage {
    guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { stop("\(path) is not a picture") }
    return image
}

func canvas(_ width: Int, _ height: Int) -> CGContext {
    guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                  space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { stop("no room for a picture of \(width) x \(height)") }
    context.interpolationQuality = .none
    return context
}

func write(_ image: CGImage?, _ path: String) {
    let url = URL(fileURLWithPath: path)
    guard let image, let out = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)
    else { stop("\(path) cannot be written") }
    CGImageDestinationAddImage(out, image, nil)
    guard CGImageDestinationFinalize(out) else { stop("\(path) cannot be written") }
    print("wrote \(url.path), \(image.width) x \(image.height)")
}

func join(_ given: [String]) {
    var gap = 24, columns: Int?, labels: [String] = [], paths: [String] = []
    var rest = given[...]
    while let word = rest.popFirst() {
        switch word {
        case "--gap": gap = rest.popFirst().flatMap { Int($0) } ?? { stop(usage) }()
        case "--columns": columns = rest.popFirst().flatMap { Int($0) } ?? { stop(usage) }()
        case "--labels": labels = (rest.popFirst() ?? { stop(usage) }()).components(separatedBy: "|")
        case _ where word.hasPrefix("--"): stop("\(word) is not an option\n\(usage)")
        default: paths.append(word)
        }
    }
    guard paths.count > 1, gap >= 0, (columns ?? 1) > 0 else { stop(usage) }
    let out = paths.removeFirst()
    guard labels.isEmpty || labels.count == paths.count else {
        stop("\(labels.count) labels for \(paths.count) pictures")
    }
    draw(paths.map(read), labels, gap, columns ?? paths.count, out)
}

func draw(_ images: [CGImage], _ labels: [String], _ gap: Int, _ columns: Int, _ out: String) {
    let rows = stride(from: 0, to: images.count, by: columns).map { Array(images[$0..<min($0 + columns, images.count)]) }
    let widths = (0..<columns).map { column in rows.compactMap { $0.dropFirst(column).first?.width }.max() ?? 0 }
    let used = widths.filter { $0 > 0 }
    let size = max(20, (used.max() ?? 0) / 24)
    let band = labels.isEmpty ? 0 : size * 2
    let heights = rows.map { $0.map(\.height).max()! + band }
    let width = used.reduce(0, +) + gap * (used.count - 1), height = heights.reduce(0, +) + gap * (rows.count - 1)
    let page = canvas(width, height)
    page.setFillColor(CGColor(colorSpace: space, components: [1, 1, 1, 1])!)
    page.fill(CGRect(x: 0, y: 0, width: width, height: height))
    var top = 0
    for (row, pictures) in rows.enumerated() {
        var left = 0
        for (column, image) in pictures.enumerated() {
            page.draw(image, in: CGRect(x: left, y: height - top - band - image.height, width: image.width, height: image.height))
            if !labels.isEmpty {
                let font = CTFontCreateWithName("Helvetica" as CFString, CGFloat(size), nil)
                let text = NSAttributedString(string: labels[row * columns + column],
                                              attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font])
                page.textPosition = CGPoint(x: left, y: height - top - band + size / 2)
                CTLineDraw(CTLineCreateWithAttributedString(text), page)
            }
            left += widths[column] + gap
        }
        top += heights[row] + gap
    }
    write(page.makeImage(), out)
}

func cut(_ given: [String]) {
    guard given.count == 6 else { stop(usage) }
    let numbers = given[1...4].compactMap { Int($0) }
    let image = read(given[5])
    guard numbers.count == 4 else { stop(usage) }
    let part = CGRect(x: numbers[0], y: numbers[1], width: numbers[2], height: numbers[3])
    guard numbers[2] > 0, numbers[3] > 0, CGRect(x: 0, y: 0, width: image.width, height: image.height).contains(part)
    else { stop("the picture is \(image.width) x \(image.height), so that part is not inside it") }
    write(image.cropping(to: part), given[0])
}

func compare(_ given: [String]) {
    guard given.count == 2 else { stop(usage) }
    let images = given.map(read)
    guard images[0].width == images[1].width, images[0].height == images[1].height else {
        print("not comparable: \(images[0].width) x \(images[0].height) and \(images[1].width) x \(images[1].height)")
        exit(1)
    }
    let width = images[0].width, height = images[0].height
    let pages = images.map { image -> CGContext in
        let page = canvas(width, height)
        page.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return page
    }
    let bytes = pages.map { $0.data!.assumingMemoryBound(to: UInt32.self) }
    var count = 0, left = width, right = -1, top = height, bottom = -1
    for y in 0..<height {
        for x in 0..<width where bytes[0][y * width + x] != bytes[1][y * width + x] {
            count += 1
            (left, right, top, bottom) = (min(left, x), max(right, x), min(top, y), max(bottom, y))
        }
    }
    guard count > 0 else { return print("the same: all \(width * height) pixels are equal") }
    print("\(count) of \(width * height) pixels differ, all inside left \(left), top \(top), "
        + "width \(right - left + 1), height \(bottom - top + 1)")
    exit(1)
}

let words = Array(CommandLine.arguments.dropFirst())
switch words.first {
case "join": join(Array(words.dropFirst()))
case "cut": cut(Array(words.dropFirst()))
case "compare": compare(Array(words.dropFirst()))
default: stop(usage)
}
