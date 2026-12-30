//
//  LEModels.swift
//  Camlo · 开幕 — 自由图层编辑器（并入自 von 的图层编辑器，GPL-3.0）
//

import SwiftUI
import UIKit

enum LEEditState: Int, CaseIterable, Identifiable {
    case sleep = 0, locked = 1, unlock = 2
    var id: Int { rawValue }
    var title: String { ["熄屏", "锁屏", "解锁"][rawValue] }
    var camlName: String { ["Sleep", "Locked", "Unlock"][rawValue] }
}

enum LELayerKind: String, Codable { case image, text, shape, emitter }

// Transition between Sleep/Locked/Unlock states.
// follow: zero springs, PosterBoard scrubs with swipe progress (true finger-following).
// fade: CASpringAnimation on opacity only (CAPlayground tendies path allows
//       opacity/cornerRadius/zPosition); geometry still scrubs with the finger.
// spring: CASpringAnimation also on position/bounds/rotation; this is a
//       triggered bounce, NOT finger-following, and is unverified on PosterBoard.
enum LETransition: String, Codable, CaseIterable, Identifiable {
    case follow, fade, spring
    var id: String { rawValue }
    var title: String { ["跟手", "淡入淡出", "弹簧回弹"][["follow","fade","spring"].firstIndex(of: rawValue)!] }
}

enum LEParticleSymbol: String, Codable, CaseIterable, Identifiable {
    case sparkle, snow, heart, star, custom
    var id: String { rawValue }
    var title: String { ["光点", "雪花", "爱心", "星星", "自定义图"][["sparkle","snow","heart","star","custom"].firstIndex(of: rawValue)!] }
    var sfName: String { ["sparkle", "snowflake", "heart.fill", "star.fill", "photo"][["sparkle","snow","heart","star","custom"].firstIndex(of: rawValue)!] }
    // Light defaults: particles sit on a dark canvas, a black default
    // reads as "no color" (von's cam5 screenshot: black snowflakes).
    var defaultColorHex: String {
        switch self {
        case .sparkle: return "#FFF3D6" // warm white dot
        case .snow: return "#FFFFFF"    // snow white
        case .heart: return "#FF5A76"
        case .star: return "#FFD166"
        case .custom: return "#FFFFFF"
        }
    }
    static var allDefaultColorHexes: Set<String> { Set(allCases.map(\.defaultColorHex)) }
}

/// Bakes a particle glyph into a bitmap with the color in its pixels.
/// UIImage.withTintColor only attaches a tint attribute; SwiftUI Canvas
/// drawing a template SF Symbol ignores it and renders black, which is
/// why cam5 snowflakes were black despite a white colorHex. Filling the
/// drawn glyph with .sourceIn writes the color into the alpha shape, so
/// preview and export both carry real colored pixels.
enum LEParticleGlyph {
    static func baked(symbol: LEParticleSymbol, color: UIColor, pointSize: CGFloat) -> UIImage? {
        let cfg = UIImage.SymbolConfiguration(pointSize: pointSize, weight: .regular)
        guard let sym = UIImage(systemName: symbol.sfName, withConfiguration: cfg) else { return nil }
        let size = sym.size
        guard size.width > 0, size.height > 0 else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = max(1, sym.scale)
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let img = renderer.image { ctx in
            let rect = CGRect(origin: .zero, size: size)
            sym.draw(in: rect)
            color.setFill()
            ctx.fill(rect, blendMode: .sourceIn)
        }
        return img.withRenderingMode(.alwaysOriginal)
    }
}

struct LELayerState: Codable, Equatable {
    var x: Double; var y: Double; var w: Double; var h: Double
    var rotation: Double; var opacity: Double
    static func lerp(_ a: LELayerState, _ b: LELayerState, _ t: Double) -> LELayerState {
        func m(_ u: Double, _ v: Double) -> Double { u + (v - u) * t }
        return LELayerState(x: m(a.x, b.x), y: m(a.y, b.y), w: m(a.w, b.w),
                          h: m(a.h, b.h), rotation: m(a.rotation, b.rotation),
                          opacity: m(a.opacity, b.opacity))
    }
}

struct LELayerItem: Identifiable, Codable, Equatable {
    var id = UUID()
    var name: String
    var kind: LELayerKind
    var hidden = false
    var foreground = false
    var imageFile: String? = nil
    var text = "文字"
    var fontSize: Double = 56
    var colorHex = "#FFFFFF"
    var color2Hex = "#7C3AED"
    var gradient = true
    var cornerRadius: Double = 24
    var transition: LETransition = .follow
    var springStiffness: Double = 300
    // Emitter (particle) settings
    var emitterEnabled = true
    var particleSymbol: LEParticleSymbol = .sparkle
    var birthRate: Double = 20
    var particleVelocity: Double = 60
    var emissionDirection: Double = -90 // CA degrees: 90 up, -90 down (geometryFlipped=0)
    var emissionSpread: Double = 60
    var particleSize: Double = 18
    var particleLifetime: Double = 4
    // Legacy projects can carry #000000 here (old hexString wrote black
    // when getRed failed on a non-sRGB picker color). Black particles on
    // the dark canvas are invisible, so treat pure black as unset and
    // fall back to the style's light default everywhere it is read.
    var effectiveParticleColorHex: String {
        colorHex.uppercased() == "#000000" ? particleSymbol.defaultColorHex : colorHex
    }
    var sleep: LELayerState
    var locked: LELayerState
    var unlock: LELayerState

    func state(_ s: LEEditState) -> LELayerState {
        switch s { case .sleep: return sleep; case .locked: return locked; case .unlock: return unlock }
    }
    mutating func setState(_ s: LEEditState, _ v: LELayerState) {
        switch s { case .sleep: sleep = v; case .locked: locked = v; case .unlock: unlock = v }
    }
    func interpolated(_ v: Double) -> LELayerState {
        let a: LELayerState, b: LELayerState, raw: Double
        if v <= 1 { a = sleep; b = locked; raw = max(0, v) }
        else { a = locked; b = unlock; raw = min(1, v - 1) }
        switch transition {
        case .follow:
            return .lerp(a, b, raw)
        case .fade:
            var out = LELayerState.lerp(a, b, raw)
            let t = raw * raw * (3 - 2 * raw) // smoothstep opacity only
            out.opacity = a.opacity + (b.opacity - a.opacity) * t
            return out
        case .spring:
            // Back-out overshoot preview of a triggered bounce (not scrubbed).
            let c = 1.2 + springStiffness / 300
            let t = 1 + (c + 1) * pow(raw - 1, 3) + c * pow(raw - 1, 2)
            return .lerp(a, b, t)
        }
    }
}

struct LEProject: Codable, Equatable {
    var name = "我的壁纸"
    var bgHex = "#0B0B10"
    var layers: [LELayerItem] = []
}

extension Color {
    init(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        var v: UInt64 = 0
        Scanner(string: s).scanHexInt64(&v)
        let r = Double((v >> 16) & 0xFF) / 255
        let g = Double((v >> 8) & 0xFF) / 255
        let b = Double(v & 0xFF) / 255
        self.init(red: r, green: g, blue: b)
    }
    var hexString: String {
        // ColorPicker colors can live in Display P3; getRed then fails
        // and leaves r=g=b=0, silently saving #000000. Convert through
        // sRGB first so the picked color is the stored color.
        let cg = UIColor(self).cgColor
        if let space = CGColorSpace(name: CGColorSpace.sRGB),
           let srgb = cg.converted(to: space, intent: .defaultIntent, options: nil),
           let c = srgb.components, c.count >= 3 {
            func byte(_ v: CGFloat) -> Int { Int(max(0, min(1, v)) * 255) }
            return String(format: "#%02X%02X%02X", byte(c[0]), byte(c[1]), byte(c[2]))
        }
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "#%02X%02X%02X", Int(r * 255), Int(g * 255), Int(b * 255))
    }
}

extension UIColor {
    convenience init(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        var v: UInt64 = 0
        Scanner(string: s).scanHexInt64(&v)
        self.init(red: CGFloat((v >> 16) & 0xFF) / 255,
                  green: CGFloat((v >> 8) & 0xFF) / 255,
                  blue: CGFloat(v & 0xFF) / 255, alpha: 1)
    }
    var rgbString: String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "%.4f %.4f %.4f", r, g, b)
    }
}

final class LEStore: ObservableObject {
    @Published var project: LEProject { didSet { scheduleSave() } }
    @Published var selectedID: UUID?
    @Published var editState: LEEditState = .locked
    @Published var previewValue: Double? = nil
    @Published var guideX = false
    @Published var guideY = false
    private var saveWork: DispatchWorkItem?
    private var imageCache: [String: UIImage] = [:]

    static var docs: URL { FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0] }
    static var projectURL: URL { docs.appendingPathComponent("layer-editor/project.json") }
    static var imagesDir: URL { docs.appendingPathComponent("layer-editor/images", isDirectory: true) }

    init() {
        if let data = try? Data(contentsOf: Self.projectURL),
           let p = try? JSONDecoder().decode(LEProject.self, from: data) {
            project = p
        } else {
            project = Self.sample()
        }
        selectedID = project.layers.last?.id
    }

    // Built-in example: no layer ever changes position, so nothing flies in.
    // Shape fades in on wake, then rotates/scales in place on unlock.
    // Two text layers cross-fade at the same spot on unlock.
    static func sample() -> LEProject {
        let shapeBase = LELayerState(x: 215, y: 570, w: 340, h: 420, rotation: 0, opacity: 1)
        var shapeSleep = shapeBase; shapeSleep.opacity = 0
        var shapeUnlock = shapeBase
        shapeUnlock.w = 380; shapeUnlock.h = 470; shapeUnlock.rotation = 8
        var shape = LELayerItem(name: "渐变", kind: .shape,
                              sleep: shapeSleep, locked: shapeBase, unlock: shapeUnlock)
        shape.colorHex = "#312E81"; shape.color2Hex = "#DB2777"; shape.cornerRadius = 170

        let textBase = LELayerState(x: 215, y: 570, w: 360, h: 90, rotation: 0, opacity: 1)
        var textSleep = textBase; textSleep.opacity = 0
        var textUnlock = textBase; textUnlock.opacity = 0
        var textA = LELayerItem(name: "文字一", kind: .text,
                              sleep: textSleep, locked: textBase, unlock: textUnlock)
        textA.text = "上滑解锁"; textA.fontSize = 54

        var textBLocked = textBase; textBLocked.opacity = 0
        var textB = LELayerItem(name: "文字二", kind: .text,
                              sleep: textSleep, locked: textBLocked, unlock: textBase)
        textB.text = "解锁了"; textB.fontSize = 54

        return LEProject(name: "示例", bgHex: "#0B0B10", layers: [shape, textA, textB])
    }

    func loadSample() {
        project = Self.sample()
        selectedID = project.layers.last?.id
        editState = .locked
        previewValue = nil
        saveNow()
    }

    private func scheduleSave() {
        saveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.saveNow() }
        saveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
    }
    func saveNow() {
        try? FileManager.default.createDirectory(at: Self.projectURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(project) {
            try? data.write(to: Self.projectURL, options: .atomic)
        }
    }
    func newProject() {
        project = LEProject(name: "我的壁纸", bgHex: "#0B0B10", layers: [])
        selectedID = nil
        editState = .locked
        previewValue = nil
        saveNow()
    }

    var selectedIndex: Int? { project.layers.firstIndex { $0.id == selectedID } }

    func image(for layer: LELayerItem) -> UIImage? {
        guard let file = layer.imageFile else { return nil }
        if let cached = imageCache[file] { return cached }
        let url = Self.imagesDir.appendingPathComponent(file)
        guard let img = UIImage(contentsOfFile: url.path) else { return nil }
        imageCache[file] = img
        return img
    }

    @discardableResult
    func storeImage(data: Data) -> String? {
        guard let raw = UIImage(data: data) else { return nil }
        // Downscale big photos so dragging re-renders stay smooth.
        let maxSide: CGFloat = 1600
        let longest = max(raw.size.width, raw.size.height)
        let img: UIImage
        if longest > maxSide {
            let f = maxSide / longest
            let size = CGSize(width: raw.size.width * f, height: raw.size.height * f)
            img = UIGraphicsImageRenderer(size: size).image { _ in
                raw.draw(in: CGRect(origin: .zero, size: size))
            }
        } else { img = raw }
        try? FileManager.default.createDirectory(at: Self.imagesDir, withIntermediateDirectories: true)
        let name = UUID().uuidString + ".png"
        let url = Self.imagesDir.appendingPathComponent(name)
        guard let png = img.pngData(), (try? png.write(to: url)) != nil else { return nil }
        imageCache[name] = img
        return name
    }

    func addImage(data: Data) {
        previewValue = nil
        guard let file = storeImage(data: data), let img = imageCache[file] else { return }
        let aspect = img.size.height / max(1, img.size.width)
        let w = 320.0
        let h = min(760.0, w * Double(aspect))
        // All three states start identical: a new layer never flies in.
        let base = LELayerState(x: 215, y: 466, w: w, h: h, rotation: 0, opacity: 1)
        var layer = LELayerItem(name: "图片 \(project.layers.filter { $0.kind == .image }.count + 1)",
                              kind: .image, sleep: base, locked: base, unlock: base)
        layer.imageFile = file
        project.layers.append(layer)
        selectedID = layer.id
    }

    func replaceImage(layerID: UUID, data: Data) {
        guard let file = storeImage(data: data),
              let i = project.layers.firstIndex(where: { $0.id == layerID }) else { return }
        project.layers[i].imageFile = file
    }

    func addText() {
        previewValue = nil
        let base = LELayerState(x: 215, y: 466, w: 340, h: 90, rotation: 0, opacity: 1)
        var layer = LELayerItem(name: "文字", kind: .text,
                              sleep: base, locked: base, unlock: base)
        layer.text = "文字"
        project.layers.append(layer)
        selectedID = layer.id
    }

    func addShape() {
        previewValue = nil
        let base = LELayerState(x: 215, y: 466, w: 280, h: 280, rotation: 0, opacity: 1)
        var layer = LELayerItem(name: "形状", kind: .shape,
                              sleep: base, locked: base, unlock: base)
        layer.colorHex = "#2563EB"; layer.color2Hex = "#7C3AED"
        project.layers.append(layer)
        selectedID = layer.id
    }

    func addEmitter() {
        previewValue = nil
        // Sleep off, locked on, unlock stronger: opacity carries the state.
        var sleep = LELayerState(x: 215, y: 466, w: 430, h: 932, rotation: 0, opacity: 0)
        sleep.opacity = 0
        let locked = LELayerState(x: 215, y: 466, w: 430, h: 932, rotation: 0, opacity: 0.85)
        let unlock = LELayerState(x: 215, y: 466, w: 430, h: 932, rotation: 0, opacity: 1)
        var layer = LELayerItem(name: "粒子", kind: .emitter,
                              sleep: sleep, locked: locked, unlock: unlock)
        layer.colorHex = layer.particleSymbol.defaultColorHex
        project.layers.append(layer)
        selectedID = layer.id
    }

    /// The (first) particle layer, if any. The toolbar particle button
    /// selects/opens this instead of stacking another full-screen emitter.
    var emitterLayer: LELayerItem? { project.layers.first { $0.kind == .emitter } }

    func setEmitterEnabled(_ id: UUID, _ on: Bool) {
        guard let i = project.layers.firstIndex(where: { $0.id == id }) else { return }
        project.layers[i].emitterEnabled = on
        saveNow()
    }

    func duplicate(_ id: UUID) {
        guard let i = project.layers.firstIndex(where: { $0.id == id }) else { return }
        var copy = project.layers[i]
        copy.id = UUID()
        copy.name += " 副本"
        for s in LEEditState.allCases {
            var st = copy.state(s); st.x += 18; st.y += 18; copy.setState(s, st)
        }
        project.layers.insert(copy, at: i + 1)
        selectedID = copy.id
        saveNow()
    }

    func delete(_ id: UUID) {
        project.layers.removeAll { $0.id == id }
        if selectedID == id { selectedID = project.layers.last?.id }
        previewValue = nil
        // Persist immediately: the debounced save alone could resurrect
        // the layer if the app is killed within the debounce window.
        saveNow()
    }

    func toggleHidden(_ id: UUID) {
        guard let i = project.layers.firstIndex(where: { $0.id == id }) else { return }
        project.layers[i].hidden.toggle()
        saveNow()
    }

    func move(_ id: UUID, by offset: Int) {
        guard let i = project.layers.firstIndex(where: { $0.id == id }) else { return }
        let j = i + offset
        guard project.layers.indices.contains(j) else { return }
        project.layers.swapAt(i, j)
        saveNow()
    }

    func centerSelected(horizontal: Bool, vertical: Bool) {
        previewValue = nil
        guard let i = selectedIndex else { return }
        var v = project.layers[i].state(editState)
        if horizontal { v.x = 215 }
        if vertical { v.y = 466 }
        project.layers[i].setState(editState, v)
    }

    func copyCurrentStateToOthers() {
        guard let i = selectedIndex else { return }
        let v = project.layers[i].state(editState)
        for s in LEEditState.allCases where s != editState {
            project.layers[i].setState(s, v)
        }
    }
}


extension LELayerItem {
    enum CodingKeys: String, CodingKey {
        case id, name, kind, hidden, foreground, imageFile, text, fontSize
        case colorHex, color2Hex, gradient, cornerRadius, transition, springStiffness
        case emitterEnabled, particleSymbol, birthRate, particleVelocity, emissionDirection
        case emissionSpread, particleSize, particleLifetime
        case sleep, locked, unlock
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "图层"
        kind = try c.decodeIfPresent(LELayerKind.self, forKey: .kind) ?? .shape
        hidden = try c.decodeIfPresent(Bool.self, forKey: .hidden) ?? false
        foreground = try c.decodeIfPresent(Bool.self, forKey: .foreground) ?? false
        imageFile = try c.decodeIfPresent(String.self, forKey: .imageFile)
        text = try c.decodeIfPresent(String.self, forKey: .text) ?? "文字"
        fontSize = try c.decodeIfPresent(Double.self, forKey: .fontSize) ?? 56
        colorHex = try c.decodeIfPresent(String.self, forKey: .colorHex) ?? "#FFFFFF"
        color2Hex = try c.decodeIfPresent(String.self, forKey: .color2Hex) ?? "#7C3AED"
        gradient = try c.decodeIfPresent(Bool.self, forKey: .gradient) ?? true
        cornerRadius = try c.decodeIfPresent(Double.self, forKey: .cornerRadius) ?? 24
        transition = try c.decodeIfPresent(LETransition.self, forKey: .transition) ?? .follow
        springStiffness = try c.decodeIfPresent(Double.self, forKey: .springStiffness) ?? 300
        emitterEnabled = try c.decodeIfPresent(Bool.self, forKey: .emitterEnabled) ?? true
        particleSymbol = try c.decodeIfPresent(LEParticleSymbol.self, forKey: .particleSymbol) ?? .sparkle
        birthRate = try c.decodeIfPresent(Double.self, forKey: .birthRate) ?? 20
        particleVelocity = try c.decodeIfPresent(Double.self, forKey: .particleVelocity) ?? 60
        emissionDirection = try c.decodeIfPresent(Double.self, forKey: .emissionDirection) ?? -90
        emissionSpread = try c.decodeIfPresent(Double.self, forKey: .emissionSpread) ?? 60
        particleSize = try c.decodeIfPresent(Double.self, forKey: .particleSize) ?? 18
        particleLifetime = try c.decodeIfPresent(Double.self, forKey: .particleLifetime) ?? 4
        sleep = try c.decode(LELayerState.self, forKey: .sleep)
        locked = try c.decode(LELayerState.self, forKey: .locked)
        unlock = try c.decode(LELayerState.self, forKey: .unlock)
    }
}
