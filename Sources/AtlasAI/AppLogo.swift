import SwiftUI
import AppKit

struct AtlasMark: View {
    static let grid: [String] = [
        "........................",
        "........................",
        "........................",
        "........................",
        ".................XXXXX..",
        ".................XXXXXX.",
        "................XXXXXXX.",
        "................XXXXXXXX",
        "..XX.....XXXXXX.XXXXXXXX",
        "..XXXX..XXXXXXXXXXXXX.XX",
        "...XXXXXXXXXXXXXX.......",
        ".....XXXXXXXXXXXX.......",
        ".......XXXXXXXXXX.......",
        ".......XXXXXXXXXX.......",
        "........XXXXXXXXX.......",
        ".........XXXXXXXX.......",
        ".........XXX..XXX.......",
        ".........XXX..XXX.......",
        ".........XXX..XXX.......",
        ".........XX....XX.......",
    ]

    var colors: [Color] = [Theme.rex, Theme.jarvis]

    var body: some View {
        GeometryReader { geo in
            let cols = CGFloat(Self.grid[0].count)
            let rows = CGFloat(Self.grid.count)
            let cell = min(geo.size.width / cols, geo.size.height / rows)
            let originX = (geo.size.width - cell * cols) / 2
            let originY = (geo.size.height - cell * rows) / 2

            Canvas { context, _ in
                let shading = GraphicsContext.Shading.linearGradient(
                    Gradient(colors: colors),
                    startPoint: CGPoint(x: originX, y: originY),
                    endPoint: CGPoint(x: originX + cell * cols, y: originY + cell * rows)
                )
                for (y, row) in Self.grid.enumerated() {
                    for (x, char) in row.enumerated() where char == "X" {
                        let rect = CGRect(
                            x: originX + CGFloat(x) * cell,
                            y: originY + CGFloat(y) * cell,
                            width: cell + 0.5,
                            height: cell + 0.5
                        )
                        context.fill(Path(rect), with: shading)
                    }
                }
            }
        }
    }
}

struct AppIconArt: View {
    let size: CGFloat

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.2237, style: .continuous)
                .fill(LinearGradient(
                    colors: [Color(hex: 0x1A2033), Color(hex: 0x0A0B0F)],
                    startPoint: .top, endPoint: .bottom
                ))
            RoundedRectangle(cornerRadius: size * 0.2237, style: .continuous)
                .strokeBorder(Color.white.opacity(0.10), lineWidth: max(1, size * 0.004))

            AtlasMark()
                .frame(width: size * 0.62, height: size * 0.52)
                .blur(radius: size * 0.05)
                .opacity(0.65)

            AtlasMark()
                .frame(width: size * 0.62, height: size * 0.52)
        }
        .frame(width: size, height: size)
    }
}

enum AppLogo {
    @MainActor
    static func statusBarImage() -> NSImage? {
        guard let image = NSImage(named: "StatusIcon") else { return nil }
        image.size = NSSize(width: 18, height: 18)
        image.isTemplate = true
        return image
    }

    @MainActor
    static func exportIconSet(to directory: URL) {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let variants: [(name: String, px: CGFloat)] = [
            ("icon_16x16", 16), ("icon_16x16@2x", 32),
            ("icon_32x32", 32), ("icon_32x32@2x", 64),
            ("icon_128x128", 128), ("icon_128x128@2x", 256),
            ("icon_256x256", 256), ("icon_256x256@2x", 512),
            ("icon_512x512", 512), ("icon_512x512@2x", 1024)
        ]
        for variant in variants {
            let renderer = ImageRenderer(content: AppIconArt(size: variant.px))
            renderer.scale = 1
            guard let image = renderer.cgImage else { continue }
            let rep = NSBitmapImageRep(cgImage: image)
            guard let png = rep.representation(using: .png, properties: [:]) else { continue }
            try? png.write(to: directory.appendingPathComponent("\(variant.name).png"))
        }
    }
}
