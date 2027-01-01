// A burst of white-ish glints that sweep through the glass, bending the light as it goes.
// The pattern is ridged Musgrave noise. The shader is compiled when the app starts.
import AppKit
import Metal
import QuartzCore
import SwiftUI

private let shader = """
#include <metal_stdlib>
using namespace metal;
struct Out { float4 pos [[position]]; float2 uv; };
struct In { float t; float seed; };

vertex Out corner(uint i [[vertex_id]]) {
    float2 p = float2((i << 1) & 2, i & 2);
    return { float4(p * 2 - 1, 0, 1), float2(p.x, 1 - p.y) };
}
float2 hash(float2 p) {
    p = float2(dot(p, float2(127.1, 311.7)), dot(p, float2(269.5, 183.3)));
    return fract(sin(p) * 43758.5453) * 2 - 1;
}
float noise(float2 p) {
    float2 i = floor(p), f = fract(p), u = f * f * f * (f * (f * 6 - 15) + 10);
    return 1.4 * mix(mix(dot(hash(i), f), dot(hash(i + float2(1, 0)), f - float2(1, 0)), u.x),
                     mix(dot(hash(i + float2(0, 1)), f - float2(0, 1)), dot(hash(i + 1), f - 1), u.x), u.y);
}
float musgrave(float2 p) {
    float sum = 0, size = 0.8, carry = 1;
    for (int k = 0; k < 3; k++) {
        float r = 1 - abs(noise(p));
        r *= r * carry;
        carry = saturate(r * 1.6);
        sum += r * size;
        size *= 0.35;
        p = p * 2.07 + 17.3;
    }
    return sum;
}
fragment float4 glimmer(Out in [[stage_in]], constant In &u [[buffer(0)]], texture2d<float> light [[texture(0)]]) {
    constexpr sampler s(filter::linear, address::clamp_to_edge);
    float2 uv = in.uv, from = uv - 1;   // measured from the bottom right, where it comes in
    float2 along = normalize(float2(-1, -0.8)), across = float2(-along.y, along.x);
    float2 bend = 0;
    float a = 0, w = 0;
    // A burst: three sweeps close behind each other, each with its own pattern.
    for (int k = 0; k < 3; k++) {
        float t = (u.t * 1.35 - k * 0.325) / 0.7;
        if (t <= 0 || t >= 1) continue;
        // Stretched across the direction of travel, so it reads as folds in glass.
        float2 q = float2(dot(from, along) * 2.6 - t * 0.9, dot(from, across) * 0.5) + u.seed + k * 9.7;
        float h = musgrave(q);
        float2 slope = float2(musgrave(q + float2(0.02, 0)) - h, musgrave(q + float2(0, 0.02)) - h) / 0.02;
        float d = dot(from, along) - mix(-0.45, 1.85, t) + 0.16 * noise(q * 0.7 + 5);
        float band = 1 - smoothstep(0.14, 0.34, abs(d));
        bend += (along * slope.x + across * slope.y) * 0.06 * band;
        a = max(a, band * 0.75);
        // Only the crests of the ridges light up, so it glints and does not smoke.
        float crest = smoothstep(0.90, 1.16, h);
        w = max(w, band * (0.22 * smoothstep(0.86, 0.90, h) + 0.74 * crest * crest));
    }
    float3 c = float3(light.sample(s, uv + bend * 0.85).r, light.sample(s, uv + bend).g, light.sample(s, uv + bend * 1.15).b);
    return float4(c * a * (1 - w) + float3(0.97, 0.985, 1) * w, a + w - a * w);
}
"""

final class Glimmer {
    static let shared = Glimmer()
    let device: MTLDevice
    let queue: MTLCommandQueue
    let pipeline: MTLRenderPipelineState

    init?() {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else { return nil }
        do {
            let library = try device.makeLibrary(source: shader, options: nil)
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = library.makeFunction(name: "corner")
            d.fragmentFunction = library.makeFunction(name: "glimmer")
            d.colorAttachments[0].pixelFormat = .bgra8Unorm
            pipeline = try device.makeRenderPipelineState(descriptor: d)
        } catch {
            NSLog("day-light: no glimmer: \(error)")
            return nil
        }
        self.device = device
        self.queue = queue
    }

    func texture(_ image: CGImage) -> MTLTexture? {
        let w = image.width, h = image.height
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: false)
        let info = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        guard let t = device.makeTexture(descriptor: d),
              let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: info) else { return nil }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        t.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: ctx.data!, bytesPerRow: w * 4)
        return t
    }

    /// `t` runs from 0 (not yet in) to 1 (gone).
    func draw(_ t: Float, seed: Float, light: MTLTexture, into target: MTLTexture) -> MTLCommandBuffer? {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0)
        guard let buffer = queue.makeCommandBuffer(), let e = buffer.makeRenderCommandEncoder(descriptor: pass) else { return nil }
        var u = SIMD2<Float>(t, seed)
        e.setRenderPipelineState(pipeline)
        e.setFragmentBytes(&u, length: 8, index: 0)
        e.setFragmentTexture(light, index: 0)
        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        e.endEncoding()
        return buffer
    }
}

/// Plays one burst, then says it is done.
struct GlimmerSweep: NSViewRepresentable {
    let light: CGImage
    let done: () -> Void
    func makeNSView(context: Context) -> GlimmerView { GlimmerView(light: light, done: done) }
    func updateNSView(_ view: GlimmerView, context: Context) {}
}

final class GlimmerView: NSView {
    let metal = CAMetalLayer()
    let light: MTLTexture?
    let done: () -> Void
    let seed = Float.random(in: 0..<50)
    let length = 1.35
    var start: CFTimeInterval?
    var link: CADisplayLink?

    init(light: CGImage, done: @escaping () -> Void) {
        self.light = Glimmer.shared?.texture(light)
        self.done = done
        super.init(frame: .zero)
        metal.device = Glimmer.shared?.device
        metal.pixelFormat = .bgra8Unorm
        metal.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        metal.isOpaque = false
        layer = metal
        wantsLayer = true
    }
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidMoveToWindow() {
        link?.invalidate()
        link = nil
        guard window != nil else { return }
        link = displayLink(target: self, selector: #selector(step))
        link?.add(to: .main, forMode: .common)
    }

    @objc func step(_ link: CADisplayLink) {
        let scale = window?.backingScaleFactor ?? 2
        metal.contentsScale = scale
        metal.drawableSize = CGSize(width: bounds.width * scale, height: bounds.height * scale)
        if start == nil { start = link.timestamp }
        let t = (link.timestamp - start!) / length
        guard t < 1, let light, let shared = Glimmer.shared else {
            link.invalidate()
            done()
            return
        }
        guard bounds.width > 0, let drawable = metal.nextDrawable() else { return }
        let buffer = shared.draw(Float(t), seed: seed, light: light, into: drawable.texture)
        buffer?.present(drawable)
        buffer?.commit()
    }
}
