// Generates an image-only PDF (no text layer) as the SC-008 / FR-20 fixture.
// Text is rasterised into a bitmap, then the bitmap alone is drawn into the PDF,
// so PDFKit extraction yields nothing and Vision OCR is the only route to the content.
//
// usage: swift make_scanned_pdf.swift <output.pdf>
import Foundation
import CoreGraphics
import CoreText

let out = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : "scanned.pdf"

let text = """
Notes on Review Cadence

A collection without a review pass becomes an archive of intentions rather
than a thinking tool. Capture is cheap; review is expensive. The asymmetry is
structural, not a failure of discipline.

Anything that lowers the cost of capture without lowering the cost of review
moves the ratio further in the wrong direction.

The distinctive phrase for retrieval testing is: cinnabar zephyr manuscript.
"""

// --- rasterise at 144 dpi ---
let scale = 2.0
let pageW = 612.0, pageH = 792.0
let pxW = Int(pageW * scale), pxH = Int(pageH * scale)

guard let bmp = CGContext(data: nil, width: pxW, height: pxH,
                          bitsPerComponent: 8, bytesPerRow: 0,
                          space: CGColorSpaceCreateDeviceRGB(),
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
    FileHandle.standardError.write("bitmap context failed\n".data(using: .utf8)!); exit(1)
}

bmp.setFillColor(CGColor(red: 0.99, green: 0.985, blue: 0.97, alpha: 1))   // faint paper tint
bmp.fill(CGRect(x: 0, y: 0, width: Double(pxW), height: Double(pxH)))

let font = CTFontCreateWithName("Helvetica" as CFString, 26 * scale, nil)
let attrs: [CFString: Any] = [
    kCTFontAttributeName: font,
    kCTForegroundColorAttributeName: CGColor(red: 0.1, green: 0.1, blue: 0.12, alpha: 1),
]
let attributed = CFAttributedStringCreate(nil, text as CFString, attrs as CFDictionary)!
let framesetter = CTFramesetterCreateWithAttributedString(attributed)

let inset = 72.0 * scale
let textRect = CGRect(x: inset, y: inset,
                      width: Double(pxW) - 2*inset, height: Double(pxH) - 2*inset)
let path = CGPath(rect: textRect, transform: nil)
let frame = CTFramesetterCreateFrame(framesetter, CFRangeMake(0, 0), path, nil)
CTFrameDraw(frame, bmp)

guard let image = bmp.makeImage() else {
    FileHandle.standardError.write("image render failed\n".data(using: .utf8)!); exit(1)
}

// --- wrap the raster in a PDF; no text operators are emitted ---
var mediaBox = CGRect(x: 0, y: 0, width: pageW, height: pageH)
guard let pdf = CGContext(URL(fileURLWithPath: out) as CFURL, mediaBox: &mediaBox, nil) else {
    FileHandle.standardError.write("pdf context failed\n".data(using: .utf8)!); exit(1)
}
pdf.beginPDFPage(nil)
pdf.draw(image, in: mediaBox)
pdf.endPDFPage()
pdf.closePDF()

print("wrote \(out)")
