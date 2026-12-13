import ArgenticCore
import CoreGraphics

/// Explicitly selected or restored output settings take precedence over startup sizing.
enum StartupSizing {
    static func windowSize(availableSize: CGSize) -> CGSize {
        guard availableSize.width.isFinite, availableSize.height.isFinite,
              availableSize.width > 0, availableSize.height > 0 else {
            return CGSize(width: 1024, height: 768)
        }
        return CGSize(
            width: max(min(480, availableSize.width), (availableSize.width * 0.9).rounded(.down)),
            height: max(min(360, availableSize.height), (availableSize.height * 0.9).rounded(.down))
        )
    }

    static func imageSize(availableSize: CGSize, displayScale: CGFloat) -> CGSize {
        guard availableSize.width.isFinite, availableSize.height.isFinite,
              availableSize.width > 0, availableSize.height > 0 else {
            return CGSize(width: 640, height: 480)
        }
        let scale = displayScale.isFinite && displayScale > 0 ? displayScale : 1
        let width = availableSize.width * scale
        let height = availableSize.height * scale
        guard width.isFinite, height.isFinite else { return CGSize(width: 640, height: 480) }
        guard let preset = Catalog.sizePresets.min(by: {
            hypot(CGFloat($0.width) - width, CGFloat($0.height) - height)
                < hypot(CGFloat($1.width) - width, CGFloat($1.height) - height)
        }) else {
            preconditionFailure("Startup sizing requires at least one size preset")
        }
        return CGSize(width: preset.width, height: preset.height)
    }

    static func fittingImageSize(
        availableSize: CGSize,
        displayScale: CGFloat,
        aspectRatio: CGFloat
    ) -> CGSize? {
        guard availableSize.width.isFinite, availableSize.height.isFinite,
              availableSize.width > 0, availableSize.height > 0,
              displayScale.isFinite, displayScale > 0,
              aspectRatio.isFinite, aspectRatio > 0 else { return nil }

        let maxWidth = min(availableSize.width * displayScale, 8192)
        let maxHeight = min(availableSize.height * displayScale, 8192)
        let width = min(maxWidth, maxHeight * aspectRatio)
        let height = width / aspectRatio
        return CGSize(
            width: max(16, width.rounded(.down)),
            height: max(16, height.rounded(.down))
        )
    }
}
