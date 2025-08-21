import Foundation
import AppKit
import CoreImage
import CoreImage.CIFilterBuiltins
#if canImport(CryptoKit)
import CryptoKit
#endif

class FolderCustomizationService: ObservableObject {
    static let shared = FolderCustomizationService()
    
    private let compositionQueue = DispatchQueue(label: "com.grm.quickfolder.composition", qos: .userInitiated)
    private let ciContext = CIContext()
    
    private init() {}
    
    // MARK: - Tile Composition
    
    /// Compose a custom tile image with tint and overlay
    func composeTileImage(
        baseImage: NSImage,
        appearance: TileAppearance,
        completion: @escaping (NSImage?) -> Void
    ) {
        compositionQueue.async { [weak self] in
            guard let self = self else {
                DispatchQueue.main.async { completion(nil) }
                return
            }
            
            let result = self.performTileComposition(baseImage: baseImage, appearance: appearance)
            DispatchQueue.main.async { completion(result) }
        }
    }
    
    private func performTileComposition(baseImage: NSImage, appearance: TileAppearance) -> NSImage? {
        guard let cgImage = baseImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return nil
        }
        
        var ciImage = CIImage(cgImage: cgImage)
        
        // Apply tint if specified
        if let tint = appearance.tint, let tintColor = tint.color {
            ciImage = applyTint(to: ciImage, color: tintColor)
        }
        
        // Apply overlay if specified
        if let overlayBookmark = appearance.overlayImageBookmark {
            ciImage = applyOverlay(
                to: ciImage,
                overlayBookmark: overlayBookmark,
                position: appearance.overlayPosition,
                scale: appearance.overlayScale,
                rounded: appearance.overlayRounded
            )
        }
        
        // Convert back to NSImage
        guard let outputCGImage = ciContext.createCGImage(ciImage, from: ciImage.extent) else {
            return nil
        }
        
        let outputImage = NSImage(cgImage: outputCGImage, size: baseImage.size)
        return outputImage
    }
    
    private func applyTint(to image: CIImage, color: NSColor) -> CIImage {
        // Convert NSColor to CIColor
        guard let ciColor = CIColor(color: color) else { return image }
        
        // Use CIFilter by name for broader deployment target compatibility
        guard let colorFilter = CIFilter(name: "CIConstantColorGenerator") else { return image }
        colorFilter.setValue(ciColor, forKey: kCIInputColorKey)
        guard let colorImage = colorFilter.outputImage?.cropped(to: image.extent) else { return image }
        
        guard let blendFilter = CIFilter(name: "CIMultiplyBlendMode") else { return image }
        blendFilter.setValue(image, forKey: kCIInputImageKey)
        blendFilter.setValue(colorImage, forKey: kCIInputBackgroundImageKey)
        
        return blendFilter.outputImage ?? image
    }
    
    private func applyOverlay(
        to baseImage: CIImage,
        overlayBookmark: Data,
        position: OverlayPosition,
        scale: Double,
        rounded: Bool
    ) -> CIImage {
        // Load overlay image from bookmark
        guard let overlayImage = loadImageFromBookmark(overlayBookmark) else {
            return baseImage
        }
        
        guard let overlayCGImage = overlayImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return baseImage
        }
        
        var overlayCI = CIImage(cgImage: overlayCGImage)
        
        // Apply rounding if requested
        if rounded {
            overlayCI = applyRoundMask(to: overlayCI)
        }
        
        // Scale the overlay
        let scaleTransform = CGAffineTransform(scaleX: scale, y: scale)
        overlayCI = overlayCI.transformed(by: scaleTransform)
        
        // Position the overlay
        let positionTransform = calculateOverlayPosition(
            baseSize: baseImage.extent.size,
            overlaySize: overlayCI.extent.size,
            position: position
        )
        overlayCI = overlayCI.transformed(by: positionTransform)
        
        // Composite the overlay onto the base image
        let compositeFilter = CIFilter.sourceOverCompositing()
        compositeFilter.inputImage = overlayCI
        compositeFilter.backgroundImage = baseImage
        
        return compositeFilter.outputImage ?? baseImage
    }
    
    private func applyRoundMask(to image: CIImage) -> CIImage {
        let radius = min(image.extent.width, image.extent.height) / 2
        let center = CGPoint(x: image.extent.midX, y: image.extent.midY)
        
        let maskFilter = CIFilter.radialGradient()
        maskFilter.center = center
        maskFilter.radius0 = Float(radius - 1)
        maskFilter.radius1 = Float(radius)
        maskFilter.color0 = CIColor.white
        maskFilter.color1 = CIColor.clear
        
        guard let mask = maskFilter.outputImage else { return image }
        
        let maskedFilter = CIFilter.blendWithMask()
        maskedFilter.inputImage = image
        maskedFilter.backgroundImage = CIImage.empty()
        maskedFilter.maskImage = mask
        
        return maskedFilter.outputImage ?? image
    }
    
    private func calculateOverlayPosition(
        baseSize: CGSize,
        overlaySize: CGSize,
        position: OverlayPosition
    ) -> CGAffineTransform {
        switch position {
        case .center:
            let x = (baseSize.width - overlaySize.width) / 2
            let y = (baseSize.height - overlaySize.height) / 2
            return CGAffineTransform(translationX: x, y: y)
            
        case .topRight:
            let padding: CGFloat = 8
            let x = baseSize.width - overlaySize.width - padding
            let y = baseSize.height - overlaySize.height - padding
            return CGAffineTransform(translationX: x, y: y)
        }
    }
    
    private func loadImageFromBookmark(_ bookmarkData: Data) -> NSImage? {
        // First try to load as TIFF data (SF Symbol)
        if let image = NSImage(data: bookmarkData) {
            return image
        }
        
        // Otherwise try as security-scoped bookmark; avoid optional-nesting by returning URL first
        let resolvedURL = withSecurityScope(bookmark: bookmarkData) { url in
            return url
        }
        return resolvedURL.flatMap { NSImage(contentsOf: $0) }
    }
    
    // MARK: - SF Symbol Rendering
    
    /// Create SF Symbol overlay image with white color and subtle shadow
    func createSFSymbolOverlay(symbolName: String, pointSize: CGFloat) -> NSImage? {
        guard let symbolImage = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil) else {
            return nil
        }
        
        // Configure symbol with white color and shadow
        let config = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .medium)
        let configuredImage = symbolImage.withSymbolConfiguration(config)
        
        // Create image with white color and shadow
        let size = CGSize(width: pointSize * 1.2, height: pointSize * 1.2)
        let image = NSImage(size: size)
        
        image.lockFocus()
        
        // Draw shadow
        let shadowContext = NSGraphicsContext.current?.cgContext
        shadowContext?.setShadow(offset: CGSize(width: 0, height: -1), blur: 2, color: NSColor.black.withAlphaComponent(0.3).cgColor)
        
        // Draw symbol in white
        NSColor.white.withAlphaComponent(0.96).set()
        let drawRect = NSRect(
            x: (size.width - pointSize) / 2,
            y: (size.height - pointSize) / 2,
            width: pointSize,
            height: pointSize
        )
        configuredImage?.draw(in: drawRect)
        
        image.unlockFocus()
        
        return image
    }
    
    /// Apply brand preset to tile appearance
    func applyBrandPreset(_ preset: BrandPreset, to appearance: inout TileAppearance) {
        // Set tint
        if let tintColor = preset.tintColor {
            appearance.tint = tintColor.tintOption
        } else {
            appearance.tint = nil
        }
        
        // Set SF Symbol overlay
        if let symbolName = preset.symbolName {
            // Create SF Symbol image
            let pointSize: CGFloat = 32 // Base size, will be scaled by overlayScale
            if let symbolImage = createSFSymbolOverlay(symbolName: symbolName, pointSize: pointSize) {
                // Convert to bookmark data (in-memory)
                if let tiffData = symbolImage.tiffRepresentation {
                    appearance.overlayImageBookmark = tiffData
                }
            }
        } else {
            appearance.overlayImageBookmark = nil
        }
        
        // Set overlay properties
        appearance.overlayPosition = preset.symbolPosition
        appearance.overlayScale = preset.symbolScale
        appearance.overlayRounded = preset.symbolRounded
        appearance.appliedPresetID = preset.id
    }
    
    // MARK: - Finder Icon Application
    
    /// Apply custom icon to Finder folder
    func applyFinderIcon(
        for item: QuickItem,
        appearance: TileAppearance,
        completion: @escaping (Bool) -> Void
    ) {
        compositionQueue.async { [weak self] in
            guard let self = self else {
                DispatchQueue.main.async { completion(false) }
                return
            }
            
            let success = self.performFinderIconApplication(for: item, appearance: appearance)
            DispatchQueue.main.async { completion(success) }
        }
    }
    
    private func performFinderIconApplication(for item: QuickItem, appearance: TileAppearance) -> Bool {
        guard let folderURL = item.lastResolvedURL else { return false }
        
        // Create the custom icon
        guard let customIcon = createFinderIcon(appearance: appearance) else { return false }
        
        // Apply to folder using security-scoped access
        return withSecurityScope(bookmark: item.bookmarkData) { _ in
            NSWorkspace.shared.setIcon(customIcon, forFile: folderURL.path, options: [])
            return true
        } ?? false
    }
    
    /// Reset Finder icon to system default
    func resetFinderIcon(for item: QuickItem, completion: @escaping (Bool) -> Void) {
        compositionQueue.async {
            guard let folderURL = item.lastResolvedURL else {
                DispatchQueue.main.async { completion(false) }
                return
            }
            
            let success = withSecurityScope(bookmark: item.bookmarkData) { _ in
                NSWorkspace.shared.setIcon(nil, forFile: folderURL.path, options: [])
                return true
            } ?? false
            
            DispatchQueue.main.async { completion(success) }
        }
    }
    
    private func createFinderIcon(appearance: TileAppearance) -> NSImage? {
        // Start with Apple's folder template
        guard let baseFolder = NSImage(named: NSImage.folderName) else { return nil }
        
        // Create icon at multiple sizes for .icns format
        let sizes: [CGFloat] = [16, 32, 64, 128, 256, 512, 1024]
        let iconImage = NSImage()
        
        for size in sizes {
            guard let representation = createIconRepresentation(
                baseFolder: baseFolder,
                appearance: appearance,
                size: CGSize(width: size, height: size)
            ) else { continue }
            
            iconImage.addRepresentation(representation)
        }
        
        return iconImage.representations.isEmpty ? nil : iconImage
    }
    
    private func createIconRepresentation(
        baseFolder: NSImage,
        appearance: TileAppearance,
        size: CGSize
    ) -> NSImageRep? {
        // Resize base folder to target size
        let resizedBase = NSImage(size: size)
        resizedBase.lockFocus()
        baseFolder.draw(in: NSRect(origin: .zero, size: size))
        resizedBase.unlockFocus()
        
        // Apply customizations
        guard let customized = performTileComposition(baseImage: resizedBase, appearance: appearance) else {
            return resizedBase.representations.first
        }
        
        return customized.representations.first
    }
    
    // MARK: - Cache Key Generation
    
    /// Generate cache key for customized tile
    func generateCustomTileCacheKey(for item: QuickItem) -> String? {
        guard let appearance = item.tileAppearance else { return nil }
        
        var components: [String] = []
        
        // Base item identifier
        components.append(item.uniqueID)
        
        // Tint
        if let tint = appearance.tint {
            components.append("tint:\(tint.rawValue)")
        }
        
        // Overlay
        if let overlayBookmark = appearance.overlayImageBookmark {
            let overlayHash = overlayBookmark.sha256
            components.append("overlay:\(overlayHash)")
            components.append("pos:\(appearance.overlayPosition.rawValue)")
            components.append("scale:\(String(format: "%.2f", appearance.overlayScale))")
            components.append("round:\(appearance.overlayRounded)")
        }
        
        let cacheKey = components.joined(separator: "-")
        return "\(cacheKey)-tilecustom"
    }
}

// MARK: - Data Extension for SHA256

private extension Data {
    var sha256: String {
        #if canImport(CryptoKit)
        let hash = SHA256.hash(data: self)
        return hash.compactMap { String(format: "%02x", $0) }.joined()
        #else
        return String(self.hashValue, radix: 16)
        #endif
    }
}