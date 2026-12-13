import AppKit
import Foundation

let dir = URL(fileURLWithPath: ".build/Sotto.iconset", isDirectory: true)
try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
for size in [16,32,128,256,512] {
    for scale in [1,2] {
        let n = size * scale
        let image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: n, pixelsHigh: n,
                                      bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                      isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0,
                                      bitsPerPixel: 0)!
        let context = NSGraphicsContext(bitmapImageRep: image)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        context.cgContext.scaleBy(x: Double(n)/1024, y: Double(n)/1024)
        let tile = NSBezierPath(roundedRect: NSRect(x: 96,y:96,width:832,height:832), xRadius:190,yRadius:190)
        let shadow = NSShadow()
        shadow.shadowBlurRadius = 27
        shadow.shadowOffset = NSSize(width: 0,height: -14)
        shadow.shadowColor = .black.withAlphaComponent(0.4)
        NSGraphicsContext.saveGraphicsState()
        shadow.set()
        NSColor.black.setFill()
        tile.fill()
        NSGraphicsContext.restoreGraphicsState()
        let top = NSColor(srgbRed:0.205,green:0.176,blue:0.288,alpha:1)
        let bottom = NSColor(srgbRed:0.058,green:0.048,blue:0.100,alpha:1)
        NSGradient(starting:bottom,ending:top)!.draw(in:tile,angle:90)
        NSColor.white.withAlphaComponent(0.25).setStroke()
        tile.lineWidth = 4
        tile.stroke()
        for i in -1...1 {
            let middle = 512.0 + Double(i) * 134
            let line=NSBezierPath()
            line.move(to:NSPoint(x:244,y:middle))
            line.curve(to:NSPoint(x:780,y:middle), controlPoint1:NSPoint(x:530,y:middle-191),
                       controlPoint2:NSPoint(x:494,y:middle+191))
            line.lineWidth = 62
            line.lineCapStyle = .round
            let color = [NSColor(srgbRed: 0.578,green:0.60,blue:1,alpha:1),
                         NSColor(srgbRed:0.788,green:0.734,blue:1,alpha:1),
                         NSColor(srgbRed:1,green:0.804,blue:0.91,alpha:1)][i+1]
            color.setStroke()
            line.stroke()
        }
        NSGraphicsContext.restoreGraphicsState()
        let name = "icon_\(size)x\(size)" + (scale == 2 ? "@2x" : "") + ".png"
        try image.representation(using:.png,properties:[:])!.write(to:dir.appendingPathComponent(name))
    }
}
