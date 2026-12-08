// Turns a normal font file (.ttf) into a Garmin font (a .png picture of the letters + a .fnt list).
// Also makes the small app icon, and a preview picture to check a font.
//
// Usage:
//   swift -O tools/makefont.swift font <font.ttf> <size> <letters> <output folder> <name> [thin] [cut]
//       thin = pixels shaved off every edge, to make the letters thinner
//       cut  = pixels taken off each side of the small cuts inside the letters, to make them narrower
//   swift -O tools/makefont.swift icon <font.ttf> <output.png>
//   swift -O tools/makefont.swift preview <font picture.png> <output.png>

import Foundation
import CoreGraphics
import CoreText
import ImageIO

// The letters are drawn this many times bigger, changed, then shrunk back. Gives smooth edges.
let detail = 4

// Empty space between letters in the font picture
let spacing = 10

// A grey picture: one number per pixel, 0 = empty, 255 = full
struct GreyPicture {
    var width: Int
    var height: Int
    var pixels: [UInt8]
}

func loadFont(_ path: String, _ size: CGFloat) -> CTFont {
    let url = URL(fileURLWithPath: path) as CFURL
    let descriptors = CTFontManagerCreateFontDescriptorsFromURL(url) as! [CTFontDescriptor]
    return CTFontCreateWithFontDescriptor(descriptors[0], size, nil)
}

func makeCanvas(_ width: Int, _ height: Int) -> CGContext {
    return CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                     space: CGColorSpace(name: CGColorSpace.sRGB)!,
                     bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
}

func savePNG(_ canvas: CGContext, _ path: String) {
    let url = URL(fileURLWithPath: path) as CFURL
    let file = CGImageDestinationCreateWithURL(url, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(file, canvas.makeImage()!, nil)
    CGImageDestinationFinalize(file)
}

// Makes the shape bigger (grow = true) or smaller (grow = false) by "radius" pixels on every side.
func changeSize(_ picture: GreyPicture, _ radius: Int, grow: Bool) -> GreyPicture {
    if radius <= 0 {
        return picture
    }
    let w = picture.width
    let h = picture.height

    // Step 1: look left and right
    var rows = [UInt8](repeating: 0, count: w * h)
    for y in 0..<h {
        for x in 0..<w {
            var value: UInt8 = grow ? 0 : 255
            for dx in -radius...radius {
                var neighbour: UInt8 = 0   // outside the picture counts as empty
                if x + dx >= 0 && x + dx < w {
                    neighbour = picture.pixels[y * w + x + dx]
                }
                value = grow ? max(value, neighbour) : min(value, neighbour)
            }
            rows[y * w + x] = value
        }
    }

    // Step 2: look up and down
    var result = [UInt8](repeating: 0, count: w * h)
    for y in 0..<h {
        for x in 0..<w {
            var value: UInt8 = grow ? 0 : 255
            for dy in -radius...radius {
                var neighbour: UInt8 = 0
                if y + dy >= 0 && y + dy < h {
                    neighbour = rows[(y + dy) * w + x]
                }
                value = grow ? max(value, neighbour) : min(value, neighbour)
            }
            result[y * w + x] = value
        }
    }
    return GreyPicture(width: w, height: h, pixels: result)
}

// Makes the letters thinner while keeping the small cuts inside them narrow:
//   1. fill in the cuts
//   2. make the filled letters thinner
//   3. put the cuts back, made narrower
func shapeLetters(_ letters: GreyPicture, fillRadius: Int, thin: Int, cut: Int) -> GreyPicture {
    let filled = changeSize(changeSize(letters, fillRadius, grow: true), fillRadius, grow: false)

    var cuts = filled
    for i in 0..<cuts.pixels.count {
        cuts.pixels[i] = filled.pixels[i] > letters.pixels[i] ? filled.pixels[i] - letters.pixels[i] : 0
    }
    let narrowCuts = changeSize(cuts, cut, grow: false)

    var result = changeSize(filled, thin, grow: false)
    for i in 0..<result.pixels.count {
        let c = narrowCuts.pixels[i]
        result.pixels[i] = result.pixels[i] > c ? result.pixels[i] - c : 0
    }
    return result
}

func makeFont(ttf: String, size: CGFloat, letters: String, outDir: String, name: String, thin: CGFloat, cut: CGFloat) {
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
    var x = spacing
    var y = spacing
    for i in 0..<count {
        let box = boxes[i]
        var left = 0
        var width = 1
        if !box.isEmpty {
            left = Int(floor(box.minX)) - 1
            width = Int(ceil(box.maxX)) - left + 1
        }
        if x + width + spacing > pictureWidth {
            x = spacing
            y += lineHeight + spacing
        }
        cellX.append(x)
        cellY.append(y)
        cellWidth.append(width)
        shiftX.append(left)
        x += width + spacing
    }
    let pictureHeight = y + lineHeight + spacing

    // Draw the letters white on black, "detail" times bigger
    let bigWidth = pictureWidth * detail
    let bigHeight = pictureHeight * detail
    let big = CGContext(data: nil, width: bigWidth, height: bigHeight, bitsPerComponent: 8, bytesPerRow: bigWidth,
                        space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
    big.setFillColor(CGColor(gray: 0, alpha: 1))
    big.fill(CGRect(x: 0, y: 0, width: bigWidth, height: bigHeight))
    big.setFillColor(CGColor(gray: 1, alpha: 1))
    big.scaleBy(x: CGFloat(detail), y: CGFloat(detail))
    for i in 0..<count {
        guard let outline = CTFontCreatePathForGlyph(font, glyphs[i], nil) else { continue }
        big.saveGState()
        // The canvas counts y from the bottom, the .fnt file counts from the top
        big.translateBy(x: CGFloat(cellX[i] - shiftX[i]), y: CGFloat(pictureHeight - cellY[i] - base))
        big.addPath(outline)
        big.fillPath()
        big.restoreGState()
    }
    let bigPixels = big.data!.bindMemory(to: UInt8.self, capacity: bigWidth * bigHeight)
    var letterPicture = GreyPicture(width: bigWidth, height: bigHeight,
                                    pixels: Array(UnsafeBufferPointer(start: bigPixels, count: bigWidth * bigHeight)))

    // Thinner letters with narrow cuts. Gaps smaller than 5% of the font size count as cuts.
    let fillRadius = Int((size * 0.025 * CGFloat(detail)).rounded())
    letterPicture = shapeLetters(letterPicture, fillRadius: fillRadius,
                                 thin: Int((thin * CGFloat(detail)).rounded()),
                                 cut: Int((cut * CGFloat(detail)).rounded()))

    // Shrink back to normal size (average each block of pixels) and save as white letters
    let canvas = makeCanvas(pictureWidth, pictureHeight)
    let out = canvas.data!.bindMemory(to: UInt8.self, capacity: pictureWidth * pictureHeight * 4)
    for py in 0..<pictureHeight {
        for px in 0..<pictureWidth {
            var total = 0
            for dy in 0..<detail {
                for dx in 0..<detail {
                    total += Int(letterPicture.pixels[(py * detail + dy) * bigWidth + px * detail + dx])
                }
            }
            let value = UInt8(total / (detail * detail))
            let i = (py * pictureWidth + px) * 4
            out[i] = value       // red
            out[i + 1] = value   // green
            out[i + 2] = value   // blue
            out[i + 3] = value   // see-through amount
        }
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

// Preview: the font picture as white letters on black, 3 times bigger, so it is easy to check by eye
func makePreview(input: String, out: String) {
    let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: input) as CFURL, nil)!
    let image = CGImageSourceCreateImageAtIndex(source, 0, nil)!
    let zoom = 3
    let width = min(image.width, 400) * zoom
    let height = image.height * zoom
    let canvas = makeCanvas(width, height)
    canvas.setFillColor(CGColor(gray: 0, alpha: 1))
    canvas.fill(CGRect(x: 0, y: 0, width: width, height: height))
    canvas.interpolationQuality = .none
    canvas.draw(image, in: CGRect(x: 0, y: 0, width: image.width * zoom, height: height))
    savePNG(canvas, out)
}

let args = CommandLine.arguments
if args[1] == "font" {
    var thin: CGFloat = 0
    var cut: CGFloat = 0
    if args.count > 7 {
        thin = CGFloat(Double(args[7])!)
    }
    if args.count > 8 {
        cut = CGFloat(Double(args[8])!)
    }
    makeFont(ttf: args[2], size: CGFloat(Double(args[3])!), letters: args[4], outDir: args[5], name: args[6],
             thin: thin, cut: cut)
} else if args[1] == "icon" {
    makeIcon(ttf: args[2], out: args[3])
} else if args[1] == "preview" {
    makePreview(input: args[2], out: args[3])
}
