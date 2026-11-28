// Turns a normal font file (.ttf) into a Garmin font (a .png picture of the letters + a .fnt list).
// Also makes the small app icon.
//
// Usage:
//   swift tools/makefont.swift font <font.ttf> <size in pixels> <letters> <output folder> <name> [thinner by pixels]
//   swift tools/makefont.swift icon <font.ttf> <output.png>

import Foundation
import CoreGraphics
import CoreText
import ImageIO

func loadFont(_ path: String, _ size: CGFloat) -> CTFont {
    let url = URL(fileURLWithPath: path) as CFURL
    let descriptors = CTFontManagerCreateFontDescriptorsFromURL(url) as! [CTFontDescriptor]
    return CTFontCreateWithFontDescriptor(descriptors[0], size, nil)
}

func makeCanvas(_ width: Int, _ height: Int) -> CGContext {
    return CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                     space: CGColorSpace(name: CGColorSpace.sRGB)!,
                     bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
}

func savePNG(_ canvas: CGContext, _ path: String) {
    let url = URL(fileURLWithPath: path) as CFURL
    let file = CGImageDestinationCreateWithURL(url, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(file, canvas.makeImage()!, nil)
    CGImageDestinationFinalize(file)
}

func makeFont(ttf: String, size: CGFloat, letters: String, outDir: String, name: String, thin: CGFloat) {
    let font = loadFont(ttf, size)

    // Look up each letter in the font
    var glyphs: [CGGlyph] = []
    var codes: [Int] = []
    for letter in letters.unicodeScalars {
        var code = UniChar(letter.value)
        var glyph: CGGlyph = 0
        CTFontGetGlyphsForCharacters(font, &code, &glyph, 1)
        glyphs.append(glyph)
        codes.append(Int(letter.value))
    }
    let count = glyphs.count

    // Size of the ink of each letter, and how far to move after it
    var boxes = [CGRect](repeating: .zero, count: count)
    CTFontGetBoundingRectsForGlyphs(font, .horizontal, glyphs, &boxes, count)
    var advances = [CGSize](repeating: .zero, count: count)
    CTFontGetAdvancesForGlyphs(font, .horizontal, glyphs, &advances, count)

    // Line height = from the highest to the lowest ink, so text centres nicely
    var top: CGFloat = 0
    var bottom: CGFloat = 0
    for box in boxes where !box.isEmpty {
        top = max(top, box.maxY)
        bottom = min(bottom, box.minY)
    }
    let base = Int(ceil(top)) + 1
    let lineHeight = base + Int(ceil(-bottom)) + 1

    // Place the letters next to each other, starting a new row when full
    let pictureWidth = 1024
    var cellX: [Int] = []
    var cellY: [Int] = []
    var cellWidth: [Int] = []
    var shiftX: [Int] = []
    var x = 0
    var y = 0
    for i in 0..<count {
        let box = boxes[i]
        var left = 0
        var width = 1
        if !box.isEmpty {
            left = Int(floor(box.minX)) - 1
            width = Int(ceil(box.maxX)) - left + 1
        }
        if x + width > pictureWidth {
            x = 0
            y += lineHeight + 1
        }
        cellX.append(x)
        cellY.append(y)
        cellWidth.append(width)
        shiftX.append(left)
        x += width + 1
    }
    let pictureHeight = y + lineHeight + 1

    // Draw the letters in white
    let canvas = makeCanvas(pictureWidth, pictureHeight)
    canvas.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
    for i in 0..<count {
        guard let outline = CTFontCreatePathForGlyph(font, glyphs[i], nil) else { continue }
        canvas.saveGState()
        // The canvas counts y from the bottom, the .fnt file counts from the top
        canvas.translateBy(x: CGFloat(cellX[i] - shiftX[i]), y: CGFloat(pictureHeight - cellY[i] - base))
        canvas.addPath(outline)
        canvas.fillPath()
        // Make the letter thinner: erase "thin" pixels along every edge
        if thin > 0 {
            canvas.setBlendMode(.clear)
            canvas.setLineWidth(thin * 2)
            canvas.addPath(outline)
            canvas.strokePath()
        }
        canvas.restoreGState()
    }
    savePNG(canvas, outDir + "/" + name + ".png")

    // Write the list of letters
    var text = "info face=\"\(name)\" size=\(Int(size)) bold=0 italic=0 charset=\"\" unicode=1 stretchH=100 smooth=1 aa=1 padding=0,0,0,0 spacing=1,1\n"
    text += "common lineHeight=\(lineHeight) base=\(base) scaleW=\(pictureWidth) scaleH=\(pictureHeight) pages=1 packed=0\n"
    text += "page id=0 file=\"\(name).png\"\n"
    text += "chars count=\(count)\n"
    for i in 0..<count {
        text += "char id=\(codes[i]) x=\(cellX[i]) y=\(cellY[i]) width=\(cellWidth[i]) height=\(lineHeight) "
        text += "xoffset=\(shiftX[i]) yoffset=0 xadvance=\(Int(advances[i].width.rounded())) page=0 chnl=15\n"
    }
    try! text.write(toFile: outDir + "/" + name + ".fnt", atomically: true, encoding: .utf8)
}

// App icon: cyan circle with a black "10" in the middle
func makeIcon(ttf: String, out: String) {
    let size = 54   // icon size the Forerunner 165 expects
    let canvas = makeCanvas(size, size)
    canvas.setFillColor(CGColor(red: 0, green: 0.78, blue: 0.86, alpha: 1))
    canvas.fillEllipse(in: CGRect(x: 1, y: 1, width: size - 2, height: size - 2))

    let font = loadFont(ttf, 25)
    let style: [NSAttributedString.Key: Any] = [
        NSAttributedString.Key(kCTFontAttributeName as String): font,
        NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 0, alpha: 1),
    ]
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: "10", attributes: style))
    let ink = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
    canvas.textPosition = CGPoint(x: (CGFloat(size) - ink.width) / 2 - ink.minX,
                                  y: (CGFloat(size) - ink.height) / 2 - ink.minY)
    CTLineDraw(line, canvas)
    savePNG(canvas, out)
}

let args = CommandLine.arguments
if args[1] == "font" {
    // Optional last value: how many pixels to shave off each edge (makes the letters thinner)
    var thin: CGFloat = 0
    if args.count > 7 {
        thin = CGFloat(Double(args[7])!)
    }
    makeFont(ttf: args[2], size: CGFloat(Double(args[3])!), letters: args[4], outDir: args[5], name: args[6], thin: thin)
} else if args[1] == "icon" {
    makeIcon(ttf: args[2], out: args[3])
}
