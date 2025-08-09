import Metal
import MetalKit
import simd
import SwiftUI

struct TerminalRenderView: NSViewRepresentable {
    // periphery:ignore
    struct InstanceData {
        var position: SIMD2<Float>
        var _padding0: UInt32 = 0
        var useDirectColor: UInt32 = 0
        var texCoords: SIMD4<Float>
        var foregroundColor: SIMD4<Float>
        var backgroundColor: SIMD4<Float>
    }

    class Coordinator: NSObject, MTKViewDelegate {
        var terminal: Terminal
        var device: MTLDevice?
        var commandQueue: MTLCommandQueue?
        var pipelineState: MTLRenderPipelineState?
        var instanceBuffer: MTLBuffer?
        var instanceCount: Int = 0
        var textureAtlas: TextureAtlas?
        var charWidth: Float = 0.03
        var charHeight: Float = 0.05
        var lineHeight: Float = 1.2
        var currentViewSize: CGSize = .zero
        var currentFontName: String = "Menlo"

        init(terminal: Terminal) {
            self.terminal = terminal
            super.init()
            setupMetal()
        }
    }

    let terminal: Terminal
    let fontSize: Double
    let fontName: String
    let onDimensionsChange: ((Int, Int) -> Void)?

    init(terminal: Terminal, fontSize: Double, fontName: String, onDimensionsChange: @escaping (Int, Int) -> Void) {
        self.terminal = terminal
        self.fontSize = fontSize
        self.fontName = fontName
        self.onDimensionsChange = onDimensionsChange
    }

    func makeNSView(context: Context) -> MTKView {
        let mtkView = MTKView()
        mtkView.delegate = context.coordinator
        mtkView.device = context.coordinator.device
        mtkView.clearColor = MTLClearColor(red: 0.0, green: 0.0, blue: 0.0, alpha: 1.0)
        mtkView.isPaused = false
        mtkView.preferredFramesPerSecond = 60
        return mtkView
    }

    func updateNSView(_: MTKView, context: Context) {
        context.coordinator.terminal = terminal

        if CGFloat(fontSize) != context.coordinator.textureAtlas?.fontSize ||
            fontName != context.coordinator.currentFontName {
            context.coordinator.updateFont(fontName: fontName, fontSize: CGFloat(fontSize))
        }

        DispatchQueue.main.async {
            onDimensionsChange?(terminal.width, terminal.height)
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(terminal: terminal)
    }
}

extension TerminalRenderView.Coordinator {
    func setupMetal() {
        guard let device = MTLCreateSystemDefaultDevice() else {
            fatalError("Metal is not supported")
        }
        self.device = device

        guard let commandQueue = device.makeCommandQueue() else {
            fatalError("Failed to create command queue")
        }
        self.commandQueue = commandQueue

        textureAtlas = TextureAtlas(device: device, fontSize: 15, fontName: currentFontName)

        charWidth = Float(textureAtlas?.charSizeInPoints.width ?? 0)
        charHeight = Float(textureAtlas?.charSizeInPoints.height ?? 0)

        guard let library = device.makeDefaultLibrary() else {
            fatalError("Failed to create library")
        }

        guard let vertexFunction = library.makeFunction(name: "textVertexShader"),
            let fragmentFunction = library.makeFunction(name: "textFragmentShader") else {
            fatalError("Failed to create shader functions")
        }

        let pipelineDescriptor = MTLRenderPipelineDescriptor()
        pipelineDescriptor.vertexFunction = vertexFunction
        pipelineDescriptor.fragmentFunction = fragmentFunction
        pipelineDescriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        pipelineDescriptor.colorAttachments[0].isBlendingEnabled = true
        pipelineDescriptor.colorAttachments[0].rgbBlendOperation = .add
        pipelineDescriptor.colorAttachments[0].alphaBlendOperation = .add
        pipelineDescriptor.colorAttachments[0].sourceRGBBlendFactor = .sourceAlpha
        pipelineDescriptor.colorAttachments[0].sourceAlphaBlendFactor = .sourceAlpha
        pipelineDescriptor.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
        pipelineDescriptor.colorAttachments[0].destinationAlphaBlendFactor = .oneMinusSourceAlpha

        do {
            pipelineState = try device.makeRenderPipelineState(descriptor: pipelineDescriptor)
        } catch {
            fatalError("Failed to create pipeline state: \(error)")
        }

        currentViewSize = CGSize(width: 800, height: 600)
        createTextMesh()
    }

    func updateFont(fontName: String, fontSize: CGFloat) {
        currentFontName = fontName
        textureAtlas?.regenerate(with: fontSize, fontName: fontName)

        charWidth = Float(textureAtlas?.charSizeInPoints.width ?? 0)
        charHeight = Float(textureAtlas?.charSizeInPoints.height ?? 0)

        if currentViewSize.width > 0 && currentViewSize.height > 0 {
            let pixelLineHeight = charHeight * lineHeight
            let termWidth = Int(Float(currentViewSize.width) / charWidth)
            let termHeight = Int(Float(currentViewSize.height) / pixelLineHeight)

            if termWidth != terminal.width || termHeight != terminal.height {
                terminal.resize(width: termWidth, height: termHeight)
            }

            createTextMesh()
        }
    }

    func createTextMesh() {
        var instanceData: [TerminalRenderView.InstanceData] = []

        let scaleFactor = Float(NSScreen.main?.backingScaleFactor ?? 2.0)

        let scaledCharWidth = charWidth * scaleFactor
        let scaledCharHeight = charHeight * scaleFactor

        let ndcCharWidth = (scaledCharWidth / Float(currentViewSize.width)) * 2.0
        let ndcCharHeight = (scaledCharHeight / Float(currentViewSize.height)) * 2.0
        let ndcLineHeight = ndcCharHeight * lineHeight

        let cells = terminal.getCellsForRendering()

        for (cell, x, y) in cells {
            let ndcX = -1.0 + Float(x) * ndcCharWidth
            let ndcY = 1.0 - Float(y) * ndcLineHeight - ndcCharHeight

            let texCoords = textureAtlas?.getTexCoords(for: cell.character) ?? (0, 0, 0, 0)

            let isEmoji = cell.character.unicodeScalars.first.map { $0.value > 127 && $0.properties.isEmoji } ?? false

            let instance = TerminalRenderView.InstanceData(
                position: SIMD2<Float>(ndcX, ndcY),
                _padding0: 0,
                useDirectColor: isEmoji ? 1 : 0,
                texCoords: SIMD4<Float>(texCoords.0, texCoords.1, texCoords.2, texCoords.3),
                foregroundColor: cell.foregroundColor,
                backgroundColor: cell.backgroundColor
            )
            instanceData.append(instance)
        }

        instanceCount = instanceData.count
        instanceBuffer = device?.makeBuffer(bytes: instanceData, length: instanceData.count * MemoryLayout<TerminalRenderView.InstanceData>.size, options: [])
    }

    func mtkView(_: MTKView, drawableSizeWillChange size: CGSize) {
        guard size.width > 0 && size.height > 0 else {
            return
        }

        currentViewSize = size

        let charWidthInPoints = Float(textureAtlas?.charSizeInPoints.width ?? 0)
        let charHeightInPoints = Float(textureAtlas?.charSizeInPoints.height ?? 0)
        let lineHeightInPoints = charHeightInPoints * lineHeight

        charWidth = charWidthInPoints
        charHeight = charHeightInPoints

        let termWidth = Int(Float(size.width) / charWidthInPoints)
        let termHeight = Int(Float(size.height) / lineHeightInPoints)

        if termWidth != terminal.width || termHeight != terminal.height {
            terminal.resize(width: termWidth, height: termHeight)
            createTextMesh()
        }
    }

    func draw(in view: MTKView) {
        createTextMesh()

        guard let drawable = view.currentDrawable,
            let renderPassDescriptor = view.currentRenderPassDescriptor,
            let commandQueue,
            let pipelineState else {
            return
        }

        guard let commandBuffer = commandQueue.makeCommandBuffer() else {
            return
        }

        guard let renderEncoder = commandBuffer.makeRenderCommandEncoder(descriptor: renderPassDescriptor) else {
            return
        }

        renderEncoder.setRenderPipelineState(pipelineState)
        if let instanceBuffer {
            renderEncoder.setVertexBuffer(instanceBuffer, offset: 0, index: 0)
        }

        let ndcCharWidth = (charWidth * Float(NSScreen.main?.backingScaleFactor ?? 2.0) / Float(currentViewSize.width)) * 2.0
        let ndcCharHeight = (charHeight * Float(NSScreen.main?.backingScaleFactor ?? 2.0) / Float(currentViewSize.height)) * 2.0
        var charSize = SIMD2<Float>(ndcCharWidth, ndcCharHeight)
        renderEncoder.setVertexBytes(&charSize, length: MemoryLayout<SIMD2<Float>>.size, index: 1)

        var screenSize = SIMD2<Float>(Float(currentViewSize.width), Float(currentViewSize.height))
        renderEncoder.setVertexBytes(&screenSize, length: MemoryLayout<SIMD2<Float>>.size, index: 2)

        if let texture = textureAtlas?.texture {
            renderEncoder.setFragmentTexture(texture, index: 0)
        }

        renderEncoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: instanceCount)

        renderEncoder.endEncoding()
        commandBuffer.present(drawable)
        commandBuffer.commit()
    }
}
