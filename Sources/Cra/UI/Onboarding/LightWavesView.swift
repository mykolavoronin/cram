import AppKit
import Metal
import QuartzCore
import SwiftUI

/// The welcome window's picture: LightWaves' seven matte waves, drawn on the GPU, or still and flat on a Mac without Metal.
struct LightPicture: View {
    /// The colour the picture is in, nil for the mark's own four.
    var colour: String?
    let dark: Bool
    /// The opening, while it plays: the waves rise and the colours glow on its clock.
    var intro: FirstLaunchIntroPlayer?

    var body: some View {
        Group {
            if LightWavesRenderer.isAvailable {
                LightWavesView(palette: LightWaves.palette(colour: colour, dark: dark), dark: dark, intro: intro)
            } else {
                StillWaves(palette: LightWaves.palette(colour: colour, dark: dark))
            }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

/// Each wave in its flat colour, as they stand at rest.
private struct StillWaves: View {
    let palette: LightWaves.Palette

    var body: some View {
        Canvas { ctx, size in
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Self.color(palette.sky)))
            for (i, colour) in palette.layers.enumerated() {
                let wave = LightWaves.layer(i, reveal: 1, clock: LightWavesNSView.stillClock)
                var p = Path()
                p.move(to: CGPoint(x: 0, y: size.height))
                for x in stride(from: 0, through: size.width, by: 4) {
                    p.addLine(to: CGPoint(x: x, y: size.height * (1 - LightWaves.crest(wave, x: (x - size.width / 2) / size.height))))
                }
                p.addLine(to: CGPoint(x: size.width, y: size.height))
                ctx.fill(p, with: .color(Self.color(colour)))
            }
        }
    }

    private static func color(_ c: LightWaves.RGB) -> Color { Color(.sRGB, red: c.x, green: c.y, blue: c.z) }
}

private struct LightWavesView: NSViewRepresentable {
    let palette: LightWaves.Palette
    let dark: Bool
    let intro: FirstLaunchIntroPlayer?

    func makeNSView(context: Context) -> LightWavesNSView { LightWavesNSView(palette: palette) }
    func updateNSView(_ view: LightWavesNSView, context: Context) { view.show(palette, dark: dark, intro: intro) }
    static func dismantleNSView(_ view: LightWavesNSView, coordinator: ()) { view.stop() }
}

/// The waves' layer and its clock. Frames are drawn off the main thread; one asked for while the last is still being
/// drawn is left out.
final class LightWavesNSView: NSView {
    /// With Reduce Motion on the waves stand still, at this moment.
    static let stillClock = 4.0

    private let waves = CAMetalLayer()
    private let drawer = LightWavesDrawer()
    private var link: CADisplayLink?
    private var start: CFTimeInterval?
    private var last: CFTimeInterval = 0
    private var aim: LightWaves.Palette
    private var now: LightWaves.Palette
    private var dark = false
    private var intro: FirstLaunchIntroPlayer?
    /// Still, and drawn as it should be: nothing to do until something changes.
    private var settled = false

    init(palette: LightWaves.Palette) {
        aim = palette
        now = palette
        super.init(frame: .zero)
        waves.device = LightWavesRenderer.device
        waves.pixelFormat = .bgra8Unorm
        waves.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        waves.framebufferOnly = true
        waves.isOpaque = true
        waves.actions = ["bounds": NSNull(), "position": NSNull(), "contents": NSNull()]
        layer = waves
        wantsLayer = true
    }

    required init?(coder: NSCoder) { fatalError() }

    /// Clicks and window drags go to what is over and under the picture.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func show(_ palette: LightWaves.Palette, dark: Bool, intro: FirstLaunchIntroPlayer?) {
        // Light to dark is macOS' own change, which nothing else in the window eases.
        if dark != self.dark { now = palette }
        aim = palette
        self.dark = dark
        self.intro = intro
        settled = false
        // The opening moves at the display's rate; afterwards the waves drift, which 30 frames a second carry.
        link?.preferredFrameRateRange = Self.rate(opening: intro != nil)
    }

    private static func rate(opening: Bool) -> CAFrameRateRange {
        opening ? CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120) : CAFrameRateRange(minimum: 24, maximum: 60, preferred: 30)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        stop()
        guard window != nil else { return }
        let l = displayLink(target: self, selector: #selector(frame(_:)))
        l.preferredFrameRateRange = Self.rate(opening: intro != nil)
        l.add(to: .main, forMode: .common)
        link = l
    }

    func stop() {
        link?.invalidate()
        link = nil
    }

    override func layout() {
        super.layout()
        resize()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        resize()
    }

    private func resize() {
        let scale = window?.backingScaleFactor ?? 2
        let size = CGSize(width: max(1, bounds.width * scale), height: max(1, bounds.height * scale))
        guard waves.drawableSize != size || waves.contentsScale != scale else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        waves.contentsScale = scale
        waves.drawableSize = size
        CATransaction.commit()
        settled = false
    }

    @objc private func frame(_ link: CADisplayLink) {
        guard !settled, bounds.width > 1, window?.occlusionState.contains(.visible) == true else { return }
        let t = link.targetTimestamp
        let origin = start ?? t
        if start == nil { start = origin; last = t }
        let still = ReduceMotion.isOn
        now = still ? aim : LightWaves.eased(now, towards: aim, dt: min(0.05, max(0, t - last)))
        last = t
        let opening = intro.map { (time: $0.elapsed(at: Date()), frame: $0.frame(at: Date())) }
        let asked = drawer.draw(in: waves, LightWavesDrawer.Picture(
            palette: now, dark: dark, aspect: Float(bounds.width / bounds.height),
            layers: (0..<LightWaves.count).map {
                LightWaves.layer($0, reveal: opening?.frame.waves ?? 1, clock: still ? Self.stillClock : t - origin)
            },
            glows: opening.map { o in
                LightWaves.markColours.indices.map { k in
                    let size = WelcomeWindow.size, dot = FirstLaunchIntro.orbitPoint(k, at: o.time)
                    return SIMD4(Float((dot.x - size.width / 2) / size.height), Float(1 - dot.y / size.height),
                                 Float(LightWaves.glow(k, at: o.time) * o.frame.stage), 0)
                }
            } ?? Array(repeating: .zero, count: LightWaves.markColours.count)))
        settled = asked && still && opening == nil
    }
}

/// Draws the picture's frames, one at a time, on a queue of its own.
private final class LightWavesDrawer: @unchecked Sendable {
    struct Picture {
        var palette: LightWaves.Palette
        var dark: Bool
        var aspect: Float
        var layers: [LightWaves.Layer]
        /// Each colour's place, in window heights as LightWaves measures, and how strongly it glows.
        var glows: [SIMD4<Float>]
    }

    private let queue = DispatchQueue(label: "cra.light-waves", qos: .userInteractive)
    private let lock = NSLock()
    private var busy = false

    /// False when the last frame is still being drawn.
    func draw(in layer: CAMetalLayer, _ picture: Picture) -> Bool {
        let free = lock.withLock { () -> Bool in
            guard !busy else { return false }
            busy = true
            return true
        }
        guard free else { return false }
        queue.async {
            LightWavesRenderer.shared?.draw(picture, in: layer)
            self.lock.withLock { self.busy = false }
        }
        return true
    }
}

/// The waves' GPU side: one device, queue and pipeline, made once, off the main thread.
private final class LightWavesRenderer: @unchecked Sendable {
    static let device = MTLCreateSystemDefaultDevice()
    static var isAvailable: Bool { device != nil }
    static let shared = LightWavesRenderer()

    private let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState

    private init?() {
        guard let device = Self.device, let queue = device.makeCommandQueue() else { return nil }
        do {
            let library = try device.makeLibrary(source: Self.source, options: nil)
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = library.makeFunction(name: "lightWavesVertex")
            d.fragmentFunction = library.makeFunction(name: "lightWavesFragment")
            d.colorAttachments[0].pixelFormat = .bgra8Unorm
            pipeline = try device.makeRenderPipelineState(descriptor: d)
        } catch {
            CraLog.note("fault: light waves: \(error)")
            return nil
        }
        self.queue = queue
    }

    /// As the shader's Scene.
    private struct Scene {
        var amplitudes: SIMD4<Float>
        var frequencies: SIMD4<Float>
        var aspect: Float
        var dark: Float
    }

    func draw(_ p: LightWavesDrawer.Picture, in layer: CAMetalLayer) {
        guard let drawable = layer.nextDrawable(), let buffer = queue.makeCommandBuffer() else { return }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = drawable.texture
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        guard let e = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        let a = LightWaves.amplitudes
        var scene = Scene(amplitudes: SIMD4(Float(a.x), Float(a.y), Float(a.z), Float(LightWaves.slope)),
                          frequencies: SIMD4(0, Float(LightWaves.secondFrequency), Float(LightWaves.thirdFrequency), Float(LightWaves.foldFrequency)),
                          aspect: p.aspect, dark: p.dark ? 1 : 0)
        let waves = p.layers.flatMap { l in
            [SIMD4<Float>(Float(l.up), Float(l.base), Float(l.frequency), Float(l.foldPhase)),
             SIMD4<Float>(Float(l.phases.x), Float(l.phases.y), Float(l.phases.z), 0)]
        }
        func float4(_ c: LightWaves.RGB) -> SIMD4<Float> { SIMD4(Float(c.x), Float(c.y), Float(c.z), 1) }
        let colours = p.palette.layers.map(float4) + [float4(p.palette.sky)]
        let dots = LightWaves.markColours.map { float4(LightWaves.rgb($0)) }
        e.setRenderPipelineState(pipeline)
        e.setFragmentBytes(&scene, length: MemoryLayout<Scene>.stride, index: 0)
        for (i, values) in [waves, colours, p.glows, dots].enumerated() {
            e.setFragmentBytes(values, length: MemoryLayout<SIMD4<Float>>.stride * values.count, index: i + 1)
        }
        e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        e.endEncoding()
        buffer.present(drawable)
        buffer.commit()
    }

    /// The mockup's picture (/mnt/project-files/first-launch, 25 Dec 2026), with the shapes LightWaves decides. A wave is
    /// matte: a soft light along its crest that falls off into it, and a soft shade on what is behind it.
    private static let source = """
    #include <metal_stdlib>
    using namespace metal;

    struct WavesOut { float4 position [[position]]; float2 uv; };
    struct Scene { float4 amplitudes; float4 frequencies; float aspect; float dark; };

    vertex WavesOut lightWavesVertex(uint vid [[vertex_id]]) {
        const float2 corners[4] = { float2(-1, -1), float2(1, -1), float2(-1, 1), float2(1, 1) };
        WavesOut o;
        o.position = float4(corners[vid], 0, 1);
        o.uv = corners[vid] * 0.5 + 0.5;
        return o;
    }

    fragment float4 lightWavesFragment(WavesOut in [[stage_in]], constant Scene &s [[buffer(0)]],
                                       constant float4 *waves [[buffer(1)]], constant float4 *colours [[buffer(2)]],
                                       constant float4 *glows [[buffer(3)]], constant float4 *dots [[buffer(4)]]) {
        const int count = \(LightWaves.count);
        float x = (in.uv.x - 0.5) * s.aspect, y = in.uv.y;
        float3 c = mix(colours[count].rgb, colours[0].rgb, smoothstep(0.0, 1.0, 1.0 - y) * 0.55);
        for (int i = 0; i < \(LightWaves.markColours.count); i++) {
            float d = length(float2(x, y) - glows[i].xy);
            c = mix(c, dots[i].rgb, glows[i].z * 0.75 * exp(-d * d * 42.0));
        }
        for (int i = 0; i < count; i++) {
            float4 w = waves[i * 2], phase = waves[i * 2 + 1];
            float h = w.y + s.amplitudes.w * x + s.amplitudes.x * sin(x * w.z + phase.x)
                + s.amplitudes.y * sin(x * s.frequencies.y + phase.y) + s.amplitudes.z * sin(x * s.frequencies.z + phase.z);
            float d = h - y;
            float fold = 0.5 + 0.5 * sin(x * s.frequencies.w + w.w);
            float shade = (0.42 - 0.12 * s.dark) * exp(-max(-d, 0.0) * (15.0 + 10.0 * fold)) * step(d, 0.0) * w.x;
            c = pow(max(c, float3(0.0)), float3(1.0 + shade));
            float3 k = pow(max(colours[i].rgb, float3(0.0)), float3(1.0 + 0.20 * smoothstep(0.0, 0.35, d)));
            k += mix(1.0 - k, k * 0.9 + 0.04, s.dark) * (0.24 * exp(-max(d, 0.0) * (6.0 + 7.0 * fold))) * (0.5 + 0.5 * fold);
            c = mix(c, k, smoothstep(-0.0016, 0.0016, d));
        }
        // Less than one step of 8 bits, so the soft falls of light don't band.
        c += (fract(sin(dot(in.position.xy, float2(12.99, 78.23))) * 43758.5) - 0.5) / 255.0;
        return float4(c, 1.0);
    }
    """
}
