#!/usr/bin/env swift
// Genera los íconos de la app: «>E» (Better Than Eminus) con la tipografía Allo sobre un color plano.
// Necesita Allo instalada en ~/Library/Fonts. Uso:
//   swift scripts/generate_app_icon.swift                 # escribe en Resources/Assets.xcassets
//   swift scripts/generate_app_icon.swift <carpeta> <peso> # pruebas: solo PNG sueltos

import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

let space = CGColorSpaceCreateDeviceRGB()
func rgb(_ hex: UInt32) -> CGColor {
    CGColor(colorSpace: space, components: [CGFloat((hex >> 16) & 0xFF) / 255, CGFloat((hex >> 8) & 0xFF) / 255,
                                            CGFloat(hex & 0xFF) / 255, 1])!
}

struct Variant {
    let name: String       // appiconset
    let preview: String    // slug de la vista previa
    let background: UInt32
    let foreground: UInt32
}

func font(_ weight: String, size: CGFloat) -> CTFont {
    let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Fonts/Allo-\(weight).otf")
    guard let descriptors = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor], let first = descriptors.first else {
        fatalError("No se encontró \(url.path)")
    }
    return CTFontCreateWithFontDescriptor(first, size, nil)
}

func render(size: Int, weight: String, background: UInt32, foreground: UInt32) -> CGImage {
    let s = CGFloat(size)
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    ctx.setFillColor(rgb(background))
    ctx.fill(CGRect(x: 0, y: 0, width: s, height: s))

    let attributes: [NSAttributedString.Key: Any] = [
        NSAttributedString.Key(kCTFontAttributeName as String): font(weight, size: s * 0.5),
        NSAttributedString.Key(kCTForegroundColorAttributeName as String): rgb(foreground),
        NSAttributedString.Key(kCTKernAttributeName as String): -s * 0.012,
    ]
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: ">E", attributes: attributes))
    // Centra por el contorno real de los glifos, no por la caja tipográfica.
    let bounds = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
    let scale = (s * 0.62) / bounds.width
    ctx.translateBy(x: s / 2, y: s / 2)
    ctx.scaleBy(x: scale, y: scale)
    ctx.textPosition = CGPoint(x: -bounds.midX, y: -bounds.midY)
    ctx.setShouldAntialias(true)
    CTLineDraw(line, ctx)
    return ctx.makeImage()!
}

func save(_ image: CGImage, _ url: URL) throws {
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
}

func writeJSON(_ object: Any, _ url: URL) throws {
    try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys]).write(to: url)
}

let args = CommandLine.arguments
if args.count > 2 {
    let folder = URL(fileURLWithPath: args[1])
    try save(render(size: 1024, weight: args[2], background: 0x1F5EFF, foreground: 0xFFFFFF),
             folder.appendingPathComponent("allo-\(args[2]).png"))
    exit(0)
}

let weight = "Black"
let variants = [
    Variant(name: "AppIcon", preview: "blue", background: 0x1F5EFF, foreground: 0xFFFFFF),
    Variant(name: "AppIconBlack", preview: "black", background: 0x000000, foreground: 0xFFFFFF),
    Variant(name: "AppIconWhite", preview: "white", background: 0xFFFFFF, foreground: 0x1F5EFF),
]
let catalog = URL(fileURLWithPath: args[0]).standardizedFileURL.deletingLastPathComponent().deletingLastPathComponent()
    .appendingPathComponent("Resources/Assets.xcassets")
let info: [String: Any] = ["author": "xcode", "version": 1]
for variant in variants {
    let set = catalog.appendingPathComponent("\(variant.name).appiconset")
    var images: [[String: Any]] = [["filename": "\(variant.name).png", "idiom": "universal", "platform": "ios", "size": "1024x1024"]]
    try save(render(size: 1024, weight: weight, background: variant.background, foreground: variant.foreground),
             set.appendingPathComponent("\(variant.name).png"))
    if variant.name == "AppIcon" {
        // Variantes del sistema para el ícono principal: oscura (azul sobre negro) y tintada (blanco sobre negro).
        for (file, appearance, color) in [("AppIcon-Dark.png", "dark", UInt32(0x4D8BFF)), ("AppIcon-Tinted.png", "tinted", UInt32(0xFFFFFF))] {
            try save(render(size: 1024, weight: weight, background: 0x000000, foreground: color), set.appendingPathComponent(file))
            images.append(["appearances": [["appearance": "luminosity", "value": appearance]], "filename": file,
                           "idiom": "universal", "platform": "ios", "size": "1024x1024"])
        }
    }
    try writeJSON(["images": images, "info": info], set.appendingPathComponent("Contents.json"))

    let previewName = "AppIconPreview-\(variant.preview)"
    let preview = catalog.appendingPathComponent("\(previewName).imageset")
    try save(render(size: 256, weight: weight, background: variant.background, foreground: variant.foreground),
             preview.appendingPathComponent("\(previewName).png"))
    try writeJSON(["images": [["filename": "\(previewName).png", "idiom": "universal"]], "info": info],
                  preview.appendingPathComponent("Contents.json"))
}
print("Íconos generados en \(catalog.path)")
