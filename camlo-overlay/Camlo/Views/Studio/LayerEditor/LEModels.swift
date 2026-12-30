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

enum LELayerKind: String, Codable { case image, text, shape }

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
        if v <= 1 { return .lerp(sleep, locked, max(0, v)) }
        return .lerp(locked, unlock, min(1, v - 1))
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
        let ui = UIColor(self)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        ui.getRed(&r, green: &g, blue: &b, alpha: &a)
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
    }

    func delete(_ id: UUID) {
        project.layers.removeAll { $0.id == id }
        if selectedID == id { selectedID = project.layers.last?.id }
    }

    func move(_ id: UUID, by offset: Int) {
        guard let i = project.layers.firstIndex(where: { $0.id == id }) else { return }
        let j = i + offset
        guard project.layers.indices.contains(j) else { return }
        project.layers.swapAt(i, j)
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
