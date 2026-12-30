//
//  LEViews.swift
//  Camlo · 开幕 — 自由图层编辑器（并入自 von 的图层编辑器，GPL-3.0）
//

import SwiftUI
import PhotosUI

struct LayerEditorView: View {
    @StateObject private var store = LEStore()
    @State private var photoItem: PhotosPickerItem?
    @State private var replaceItem: PhotosPickerItem?
    @State private var replaceTarget: UUID?
    @State private var showLayers = false
    @State private var showInspector = false
    @State private var showExport = false
    @State private var showParticle = false
    @State private var confirmNew = false
    @State private var confirmSample = false
    @State private var showAddMenu = false
    @State private var showPhotoPicker = false
    @State private var playing = false
    @State private var confirmDelete = false

    var body: some View {
            VStack(spacing: 10) {
                Picker("状态", selection: $store.editState) {
                    ForEach(LEEditState.allCases) { s in Text(s.title).tag(s) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .onChange(of: store.editState) { _ in store.previewValue = nil }

                LECanvasView(store: store, onAddLayer: { showAddMenu = true })
                    .padding(.horizontal, 16)

                previewBar
                toolbar
            }
            .padding(.vertical, 8)
            .background(Color(.systemBackground))
            .navigationTitle("图层编辑器")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Button("新建项目") { confirmNew = true }
                        Button("载入示例") { confirmSample = true }
                    } label: { Image(systemName: "doc.badge.plus") }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("导出") { showExport = true }
                        .fontWeight(.semibold)
                }
            }
            .confirmationDialog("新建项目会替换当前项目", isPresented: $confirmNew, titleVisibility: .visible) {
                Button("新建项目", role: .destructive) { store.newProject() }
                Button("取消", role: .cancel) {}
            }
            .confirmationDialog("载入示例会替换当前项目", isPresented: $confirmSample, titleVisibility: .visible) {
                Button("载入示例", role: .destructive) { store.loadSample() }
                Button("取消", role: .cancel) {}
            }
            .confirmationDialog("删除选中图层？", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("删除图层", role: .destructive) {
                    if let id = store.selectedID { store.delete(id) }
                }
                Button("取消", role: .cancel) {}
            }
            .confirmationDialog("添加图层", isPresented: $showAddMenu, titleVisibility: .visible) {
                Button("图片") { showPhotoPicker = true }
                Button("文字") { store.addText() }
                Button("形状") { store.addShape() }
                Button("粒子") { openParticle() }
                Button("取消", role: .cancel) {}
            }
            .photosPicker(isPresented: $showPhotoPicker, selection: $photoItem, matching: .images)
            .sheet(isPresented: $showLayers) { LELayersSheet(store: store) }
            .sheet(isPresented: $showInspector) {
                LEInspectorSheet(store: store, onReplaceImage: { id in
                    replaceTarget = id
                    showInspector = false
                })
            }
            .sheet(isPresented: $showExport) { LEExportSheet(store: store) }
            .sheet(isPresented: $showParticle) {
                LEParticleSheet(store: store, onReplaceImage: { id in
                    replaceTarget = id
                    showParticle = false
                })
            }
            .onChange(of: photoItem) { item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self) {
                        await MainActor.run { store.addImage(data: data) }
                    }
                }
            }
            .onChange(of: replaceItem) { item in
                guard let item, let target = replaceTarget else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self) {
                        await MainActor.run { store.replaceImage(layerID: target, data: data) }
                    }
                }
            }
            .photosPicker(isPresented: Binding(get: { replaceTarget != nil },
                                               set: { if !$0 { replaceTarget = nil } }),
                          selection: $replaceItem, matching: .images)
    }

    private var previewBar: some View {
        HStack(spacing: 12) {
            Button {
                playPreview()
            } label: {
                Image(systemName: playing ? "pause.fill" : "play.fill")
                    .frame(width: 28, height: 28)
            }
            Text("熄屏").font(.caption).foregroundStyle(.secondary)
            Slider(value: Binding(get: { store.previewValue ?? Double(store.editState.rawValue) },
                                  set: { store.previewValue = $0 }), in: 0...2)
            Text("解锁").font(.caption).foregroundStyle(.secondary)
            if store.previewValue != nil {
                Button("编辑") { store.previewValue = nil }
                    .font(.caption)
            }
        }
        .padding(.horizontal, 16)
    }

    private func playPreview() {
        if playing { playing = false; return }
        playing = true
        store.previewValue = 0
        Task {
            let steps = 90
            for i in 1...steps {
                if !playing { return }
                try? await Task.sleep(nanoseconds: 28_000_000)
                await MainActor.run { store.previewValue = Double(i) / Double(steps) * 2 }
            }
            await MainActor.run { playing = false }
        }
    }

    // Particle button never stacks a second full-screen emitter (that read
    // as "can only add, cannot cancel"): with no emitter it adds one, with
    // one it selects it; either way the particle panel opens so the on/off
    // switch, styles and delete are right there.
    private func openParticle() {
        store.previewValue = nil
        if let e = store.emitterLayer {
            store.selectedID = e.id
        } else {
            store.addEmitter()
        }
        showParticle = true
    }

    private var toolbar: some View {
        HStack(spacing: 4) {
            Button { showPhotoPicker = true } label: { toolLabel("photo", "图片") }
            Button { store.addText() } label: { toolLabel("textformat", "文字") }
            Button { store.addShape() } label: { toolLabel("square.on.circle", "形状") }
            Button { openParticle() } label: {
                toolLabel("sparkles", store.emitterLayer.map { $0.emitterEnabled && !$0.hidden ? "粒子·开" : "粒子·关" } ?? "粒子")
            }
            Button { showLayers = true } label: { toolLabel("square.3.layers.3d", "图层") }
            Button { store.previewValue = nil; showInspector = true } label: { toolLabel("slider.horizontal.3", "属性") }
                .disabled(store.selectedID == nil)
            Button { confirmDelete = true } label: { toolLabel("trash", "删除") }
                .foregroundStyle(.red)
                .disabled(store.selectedID == nil)
        }
        .padding(.horizontal, 8)
    }

    private func toolLabel(_ icon: String, _ title: String) -> some View {
        VStack(spacing: 3) {
            Image(systemName: icon).font(.system(size: 20))
            Text(title).font(.caption2)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .contentShape(Rectangle())
    }
}

struct LECanvasView: View {
    @ObservedObject var store: LEStore
    var onAddLayer: () -> Void = {}

    var body: some View {
        GeometryReader { geo in
            let scale = min(geo.size.width / 430, geo.size.height / 932)
            let w = 430 * scale
            let h = 932 * scale
            ZStack {
                Color(hex: store.project.bgHex)
                    .contentShape(Rectangle())
                    .onTapGesture { store.selectedID = nil }
                ForEach(store.project.layers.filter { !$0.foreground }) { layer in
                    if !layer.hidden { LELayerView(store: store, layer: layer, scale: scale) }
                }
                clockOverlay(scale: scale)
                ForEach(store.project.layers.filter { $0.foreground }) { layer in
                    if !layer.hidden { LELayerView(store: store, layer: layer, scale: scale) }
                }
                if store.guideX {
                    Rectangle().fill(Color.accentColor).frame(width: 1.5, height: h)
                        .position(x: 215 * scale, y: h / 2).allowsHitTesting(false)
                }
                if store.guideY {
                    Rectangle().fill(Color.accentColor).frame(width: w, height: 1.5)
                        .position(x: w / 2, y: 466 * scale).allowsHitTesting(false)
                }
                if store.project.layers.isEmpty {
                    Button(action: onAddLayer) {
                        Label("添加图层", systemImage: "plus")
                            .font(.headline)
                            .padding(.horizontal, 28)
                            .padding(.vertical, 14)
                            .background(Color.white)
                            .foregroundStyle(Color.black)
                            .clipShape(Capsule())
                    }
                }
            }
            .frame(width: w, height: h)
            .clipShape(RoundedRectangle(cornerRadius: 28 * scale + 8))
            .overlay(RoundedRectangle(cornerRadius: 28 * scale + 8)
                .stroke(Color.primary.opacity(0.12), lineWidth: 1))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func clockOverlay(scale: Double) -> some View {
        let v = store.previewValue ?? Double(store.editState.rawValue)
        let opacity = v < 0.5 ? v * 2 : (v > 1.5 ? (2 - v) * 2 : 1)
        return VStack(spacing: 2 * scale) {
            Text("12月29日 星期二")
                .font(.system(size: 17 * scale, weight: .medium))
            Text("9:41")
                .font(.system(size: 76 * scale, weight: .bold, design: .rounded))
        }
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.25), radius: 6, y: 2)
        .opacity(max(0, min(1, opacity)))
        .position(x: 215 * scale, y: 150 * scale)
        .allowsHitTesting(false)
    }
}

struct LELayerView: View {
    @ObservedObject var store: LEStore
    let layer: LELayerItem
    let scale: Double
    @State private var dragStart: LELayerState?
    @State private var pinchStart: LELayerState?
    @State private var rotateStart: LELayerState?

    private var current: LELayerItem {
        store.project.layers.first { $0.id == layer.id } ?? layer
    }
    private var st: LELayerState {
        if let v = store.previewValue { return current.interpolated(v) }
        return current.state(store.editState)
    }
    private var selected: Bool { store.selectedID == layer.id && store.previewValue == nil }

    @State private var resizeStart: LELayerState?

    var body: some View {
        if current.kind == .emitter {
            emitterBody
        } else {
            layerBody
        }
    }

    // A particle layer is a full-screen effect: it must not swallow every
    // canvas touch (it used to cover all layers below, its delete badge was
    // clipped at the canvas corner, and nothing underneath could be
    // selected). Preview is non-interactive; selection/switch/styles/delete
    // live in the particle panel, layers list and toolbar. The inset badge
    // stays inside the canvas so it is actually tappable.
    private var emitterBody: some View {
        ZStack {
            if current.emitterEnabled {
                content
                    .frame(width: max(4, st.w * scale), height: max(4, st.h * scale))
                    .clipped()
                    // Sleep opacity is 0 by design; while editing that
                    // state with the layer selected, show particles faintly
                    // so color/style edits are visible. Preview scrubbing
                    // (previewValue set) keeps the true opacity.
                    .opacity(selected && store.previewValue == nil ? max(st.opacity, 0.35) : st.opacity)
                    .allowsHitTesting(false)
            }
            if selected {
                Rectangle()
                    .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                    .frame(width: max(4, st.w * scale), height: max(4, st.h * scale))
                    .allowsHitTesting(false)
                if !current.emitterEnabled {
                    Text("粒子已关")
                        .font(.caption.bold())
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(Color.black.opacity(0.55), in: Capsule())
                        .foregroundStyle(.white)
                        .allowsHitTesting(false)
                }
            }
        }
        .frame(width: max(4, st.w * scale), height: max(4, st.h * scale))
        .overlay(alignment: .topTrailing) {
            if selected { deleteBadge.offset(x: -10, y: 10) }
        }
        .rotationEffect(.degrees(st.rotation))
        .position(x: st.x * scale, y: st.y * scale)
    }

    private var layerBody: some View {
        // Gestures attach to the layer's own frame BEFORE .position, with an
        // explicit contentShape, so hit-testing is the layer rect only and
        // drag / pinch / rotate no longer swallow each other canvas-wide.
        content
            .frame(width: max(4, st.w * scale), height: max(4, st.h * scale))
            .clipped()
            .contentShape(Rectangle().inset(by: -16))
            .opacity(st.opacity)
            .gesture(dragGesture)
            .simultaneousGesture(TapGesture(count: 2).onEnded {
                store.selectedID = layer.id
                store.centerSelected(horizontal: true, vertical: true)
            })
            .simultaneousGesture(pinchGesture)
            .simultaneousGesture(rotateGesture)
            .overlay {
                if selected {
                    Rectangle()
                        .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                        .allowsHitTesting(false)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if selected { resizeHandle }
            }
            .overlay(alignment: .topTrailing) {
                if selected { deleteBadge.offset(x: 13, y: -13) }
            }
            .rotationEffect(.degrees(st.rotation))
            .position(x: st.x * scale, y: st.y * scale)
    }

    // Visible delete affordance on the selected layer: deletion used to
    // exist only as a hidden list swipe and a buried inspector button.
    private var deleteBadge: some View {
        Button {
            store.delete(layer.id)
        } label: {
            Image(systemName: "trash.fill")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 26, height: 26)
                .background(Color.red, in: Circle())
                .overlay(Circle().stroke(Color.white, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
        .contentShape(Circle().inset(by: -10))
    }

    // Single-finger corner handle: drag to resize width/height directly.
    private var resizeHandle: some View {
        Circle()
            .fill(Color.white)
            .overlay(Circle().stroke(Color.accentColor, lineWidth: 2))
            .frame(width: 26, height: 26)
            .overlay {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Color.accentColor)
            }
            .offset(x: 13, y: 13)
            .contentShape(Circle().inset(by: -10))
            .highPriorityGesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .global)
                    .onChanged { value in
                        store.selectedID = layer.id
                        store.previewValue = nil
                        if resizeStart == nil { resizeStart = current.state(store.editState) }
                        guard let start = resizeStart else { return }
                        update {
                            $0.w = max(10, start.w + value.translation.width / scale)
                            $0.h = max(10, start.h + value.translation.height / scale)
                        }
                    }
                    .onEnded { _ in resizeStart = nil }
            )
    }

    @ViewBuilder private var content: some View {
        switch current.kind {
        case .image:
            if let img = store.image(for: current) {
                Image(uiImage: img).resizable().scaledToFill()
                    .frame(width: max(4, st.w * scale), height: max(4, st.h * scale))
                    .clipped()
            } else {
                Color.gray.opacity(0.5)
            }
        case .text:
            Text(current.text)
                .font(.system(size: max(6, current.fontSize * scale), weight: .bold))
                .foregroundStyle(Color(hex: current.colorHex))
                .multilineTextAlignment(.center)
                .lineLimit(nil)
        case .emitter:
            LEParticlePreview(layer: current, store: store, scale: scale,
                              w: max(4, st.w * scale), h: max(4, st.h * scale))
        case .shape:
            RoundedRectangle(cornerRadius: current.cornerRadius * scale)
                .fill(current.gradient
                      ? AnyShapeStyle(LinearGradient(colors: [Color(hex: current.colorHex),
                                                              Color(hex: current.color2Hex)],
                                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                      : AnyShapeStyle(Color(hex: current.colorHex)))
        }
    }

    private func update(_ mutate: (inout LELayerState) -> Void) {
        guard store.previewValue == nil,
              let i = store.project.layers.firstIndex(where: { $0.id == layer.id }) else { return }
        var v = store.project.layers[i].state(store.editState)
        mutate(&v)
        store.project.layers[i].setState(store.editState, v)
    }

    private var dragGesture: some Gesture {
        // coordinateSpace .global is essential: with the default local space
        // the space moves with the layer, so translation feeds back on
        // itself and the layer lags/jitters instead of tracking the finger.
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .onChanged { value in
                store.selectedID = layer.id
                store.previewValue = nil
                guard pinchStart == nil, rotateStart == nil else { return }
                if dragStart == nil { dragStart = current.state(store.editState) }
                guard let start = dragStart else { return }
                var nx = start.x + value.translation.width / scale
                var ny = start.y + value.translation.height / scale
                let snap = 10.0 / scale
                store.guideX = abs(nx - 215) < snap
                store.guideY = abs(ny - 466) < snap
                if store.guideX { nx = 215 }
                if store.guideY { ny = 466 }
                update { $0.x = nx; $0.y = ny }
            }
            .onEnded { _ in
                dragStart = nil
                store.guideX = false
                store.guideY = false
            }
    }

    private var pinchGesture: some Gesture {
        MagnificationGesture()
            .onChanged { value in
                store.selectedID = layer.id
                store.previewValue = nil
                dragStart = nil; store.guideX = false; store.guideY = false
                if pinchStart == nil { pinchStart = current.state(store.editState) }
                guard let start = pinchStart else { return }
                let f = max(0.1, min(6, value))
                update {
                    $0.w = max(10, start.w * f)
                    $0.h = max(10, start.h * f)
                }
            }
            .onEnded { _ in pinchStart = nil }
    }

    private var rotateGesture: some Gesture {
        RotationGesture()
            .onChanged { value in
                store.selectedID = layer.id
                store.previewValue = nil
                dragStart = nil; store.guideX = false; store.guideY = false
                if rotateStart == nil { rotateStart = current.state(store.editState) }
                guard let start = rotateStart else { return }
                update { $0.rotation = start.rotation + value.degrees }
            }
            .onEnded { _ in rotateStart = nil }
    }
}

struct LELayersSheet: View {
    @ObservedObject var store: LEStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(Array(store.project.layers.enumerated()).reversed(), id: \.element.id) { _, layer in
                    HStack(spacing: 12) {
                        Image(systemName: icon(layer.kind))
                            .foregroundStyle(.secondary)
                            .frame(width: 24)
                        Text(layer.name)
                            .fontWeight(store.selectedID == layer.id ? .semibold : .regular)
                        Spacer()
                        if layer.foreground {
                            Text("时间上层").font(.caption).foregroundStyle(.secondary)
                        }
                        Button {
                            store.toggleHidden(layer.id)
                        } label: {
                            Image(systemName: layer.hidden ? "eye.slash" : "eye")
                        }
                        .buttonStyle(.borderless)
                        Button {
                            store.duplicate(layer.id)
                        } label: {
                            Image(systemName: "plus.square.on.square")
                        }
                        .buttonStyle(.borderless)
                        Button(role: .destructive) {
                            store.delete(layer.id)
                        } label: {
                            Image(systemName: "trash")
                                .foregroundStyle(.red)
                        }
                        .buttonStyle(.borderless)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { store.selectedID = layer.id }
                    .contextMenu {
                        Button { store.duplicate(layer.id) } label: {
                            Label("复制", systemImage: "plus.square.on.square")
                        }
                        Button { store.toggleHidden(layer.id) } label: {
                            Label(layer.hidden ? "显示" : "隐藏",
                                  systemImage: layer.hidden ? "eye" : "eye.slash")
                        }
                        Button { store.move(layer.id, by: 1) } label: {
                            Label("上移一层", systemImage: "chevron.up")
                        }
                        Button { store.move(layer.id, by: -1) } label: {
                            Label("下移一层", systemImage: "chevron.down")
                        }
                        Button(role: .destructive) { store.delete(layer.id) } label: {
                            Label("删除", systemImage: "trash")
                        }
                    }
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) { store.delete(layer.id) } label: {
                            Label("删除", systemImage: "trash")
                        }
                        Button { store.duplicate(layer.id) } label: {
                            Label("复制", systemImage: "plus.square.on.square")
                        }
                    }
                    .swipeActions(edge: .leading) {
                        Button { store.move(layer.id, by: 1) } label: {
                            Label("上移", systemImage: "chevron.up")
                        }
                        Button { store.move(layer.id, by: -1) } label: {
                            Label("下移", systemImage: "chevron.down")
                        }
                    }
                }
                .onMove { from, to in
                    // List shows top layer first; map back to storage order.
                    var reversed = Array(store.project.layers.reversed())
                    reversed.move(fromOffsets: from, toOffset: to)
                    store.project.layers = Array(reversed.reversed())
                    store.saveNow()
                }
            }
            .navigationTitle("图层")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { EditButton() }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
            .overlay {
                if store.project.layers.isEmpty {
                    Text("还没有图层").foregroundStyle(.secondary)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func icon(_ kind: LELayerKind) -> String {
        switch kind { case .image: return "photo"; case .text: return "textformat"; case .shape: return "square.on.circle"; case .emitter: return "sparkles" }
    }
}


/// Particle switch + style grid + parameters. Shared by the particle sheet
/// (opened from the toolbar particle button) and the inspector, where it now
/// sits at the top instead of buried under state/layer/transition sections.
struct LEParticleControls: View {
    @ObservedObject var store: LEStore
    let index: Int
    var onReplaceImage: (UUID) -> Void

    private var layer: LELayerItem? {
        store.project.layers.indices.contains(index) ? store.project.layers[index] : nil
    }
    private func binding<T>(_ keyPath: WritableKeyPath<LELayerItem, T>) -> Binding<T> {
        let fallback = store.project.layers.indices.contains(index)
            ? store.project.layers[index][keyPath: keyPath]
            : LELayerItem(name: "", kind: .emitter,
                          sleep: LELayerState(x: 0, y: 0, w: 0, h: 0, rotation: 0, opacity: 0),
                          locked: LELayerState(x: 0, y: 0, w: 0, h: 0, rotation: 0, opacity: 0),
                          unlock: LELayerState(x: 0, y: 0, w: 0, h: 0, rotation: 0, opacity: 0))[keyPath: keyPath]
        return Binding(get: {
                            guard store.project.layers.indices.contains(index) else { return fallback }
                            return store.project.layers[index][keyPath: keyPath]
                        },
                       set: {
                            guard store.project.layers.indices.contains(index) else { return }
                            store.project.layers[index][keyPath: keyPath] = $0
                            store.saveNow()
                        })
    }

    var body: some View {
        if let layer {
            // Turning on also un-hides: hidden is a second off-switch and
            // having the panel say 开 while hidden kept it invisible would
            // recreate the original confusion.
            Toggle("粒子开关", isOn: Binding(
                get: { layer.emitterEnabled && !layer.hidden },
                set: { on in
                    store.project.layers[index].emitterEnabled = on
                    if on { store.project.layers[index].hidden = false }
                    store.saveNow()
                }))
                .fontWeight(.semibold)
            if !layer.emitterEnabled {
                Text("已关：预览不显示，导出也不带粒子。图层保留，随时可再开。")
                    .font(.caption).foregroundStyle(.secondary)
            }
            // Style grid: all five visible at once, tap to switch. The old
            // menu picker at the form bottom read as "only one style".
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 8) {
                ForEach(LEParticleSymbol.allCases) { sym in
                    Button {
                        // Switching style adopts that style's light default
                        // color (snow white, warm dot, pink heart...) unless
                        // the user picked a custom color of their own.
                        let cur = store.project.layers[index].effectiveParticleColorHex
                        store.project.layers[index].particleSymbol = sym
                        if LEParticleSymbol.allDefaultColorHexes.contains(cur.uppercased()) {
                            store.project.layers[index].colorHex = sym.defaultColorHex
                        }
                        store.saveNow()
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: sym == .sparkle ? "circle.fill" : sym.sfName)
                                .font(.system(size: 20))
                            Text(sym.title).font(.caption2)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(layer.particleSymbol == sym
                                    ? Color.accentColor.opacity(0.18)
                                    : Color.secondary.opacity(0.08),
                                    in: RoundedRectangle(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10)
                            .stroke(layer.particleSymbol == sym ? Color.accentColor : Color.clear,
                                    lineWidth: 1.5))
                    }
                    .buttonStyle(.plain)
                }
            }
            if layer.particleSymbol == .custom {
                Button("选自定义粒子图") { onReplaceImage(layer.id) }
            }
            ColorPicker("粒子颜色", selection: Binding(
                get: { Color(hex: layer.effectiveParticleColorHex) },
                set: { store.project.layers[index].colorHex = $0.hexString; store.saveNow() }))
            LENumberRow(title: "数量/秒", value: binding(\.birthRate), range: 1...120)
            LENumberRow(title: "速度", value: binding(\.particleVelocity), range: 0...400)
            Picker("方向", selection: binding(\.emissionDirection)) {
                Text("下落").tag(-90.0)
                Text("上升").tag(90.0)
                Text("向右").tag(0.0)
                Text("向左").tag(180.0)
            }
            .pickerStyle(.segmented)
            LENumberRow(title: "扩散角度", value: binding(\.emissionSpread), range: 0...360, unit: "°")
            LENumberRow(title: "粒子大小", value: binding(\.particleSize), range: 4...80)
            LENumberRow(title: "生命周期", value: binding(\.particleLifetime), range: 1...12, unit: "s")
            Text("三态强弱靠各状态透明度：熄屏 0、锁屏开、解锁更亮，在属性里切状态改。")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}

/// Dedicated particle panel: switch, styles, parameters and delete in one
/// obvious place, opened by the toolbar particle button.
struct LEParticleSheet: View {
    @ObservedObject var store: LEStore
    var onReplaceImage: (UUID) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                if let e = store.emitterLayer,
                   let i = store.project.layers.firstIndex(where: { $0.id == e.id }) {
                    Section("粒子") {
                        LEParticleControls(store: store, index: i, onReplaceImage: onReplaceImage)
                    }
                    Section {
                        Button("删除粒子图层", role: .destructive) {
                            store.delete(e.id)
                            dismiss()
                        }
                    }
                } else {
                    Section {
                        Button("添加粒子") { store.addEmitter() }
                    }
                }
            }
            .navigationTitle("粒子")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("完成") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

struct LEInspectorSheet: View {
    @ObservedObject var store: LEStore
    var onReplaceImage: (UUID) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if let i = store.selectedIndex {
                    form(index: i)
                } else {
                    Text("先选中一个图层").foregroundStyle(.secondary)
                }
            }
            .navigationTitle("属性")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("完成") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }

    // Index-based bindings must survive the layer being deleted while the
    // sheet dismisses: fall back to the captured value instead of indexing
    // out of range (deleting the last layer used to risk a crash here).
    private func binding<T>(_ keyPath: WritableKeyPath<LELayerItem, T>, index: Int) -> Binding<T> {
        let fallback = store.project.layers[index][keyPath: keyPath]
        return Binding(get: {
                            guard store.project.layers.indices.contains(index) else { return fallback }
                            return store.project.layers[index][keyPath: keyPath]
                        },
                       set: {
                            guard store.project.layers.indices.contains(index) else { return }
                            store.project.layers[index][keyPath: keyPath] = $0
                        })
    }
    private func stateBinding(_ keyPath: WritableKeyPath<LELayerState, Double>, index: Int) -> Binding<Double> {
        let fallback = store.project.layers[index].state(store.editState)[keyPath: keyPath]
        return Binding(get: {
                            guard store.project.layers.indices.contains(index) else { return fallback }
                            return store.project.layers[index].state(store.editState)[keyPath: keyPath]
                        },
                       set: {
                            guard store.project.layers.indices.contains(index) else { return }
                            var v = store.project.layers[index].state(store.editState)
                            v[keyPath: keyPath] = $0
                            store.project.layers[index].setState(store.editState, v)
                        })
    }

    @ViewBuilder private func form(index i: Int) -> some View {
        let layer = store.project.layers[i]
        Form {
            Section {
                Button("复制图层") { store.duplicate(layer.id) }
                Button("删除图层", role: .destructive) {
                    store.delete(layer.id)
                    dismiss()
                }
            }

            if layer.kind == .emitter {
                Section("粒子") {
                    LEParticleControls(store: store, index: i, onReplaceImage: onReplaceImage)
                }
            }

            Section("\(store.editState.title)状态") {
                LENumberRow(title: "X", value: stateBinding(\.x, index: i), range: -215...645)
                LENumberRow(title: "Y", value: stateBinding(\.y, index: i), range: -200...1132)
                LENumberRow(title: "宽", value: stateBinding(\.w, index: i), range: 10...860)
                LENumberRow(title: "高", value: stateBinding(\.h, index: i), range: 10...1864)
                LENumberRow(title: "旋转", value: stateBinding(\.rotation, index: i), range: -360...360, unit: "°")
                HStack {
                    Text("透明度")
                    Slider(value: stateBinding(\.opacity, index: i), in: 0...1)
                    Text("\(Int(layer.state(store.editState).opacity * 100))%")
                        .monospacedDigit().frame(width: 44, alignment: .trailing)
                }
                HStack {
                    Button("水平置中") { store.centerSelected(horizontal: true, vertical: false) }
                    Spacer()
                    Button("垂直置中") { store.centerSelected(horizontal: false, vertical: true) }
                    Spacer()
                    Button("完全置中") { store.centerSelected(horizontal: true, vertical: true) }
                }
                Button("复制当前状态到其他状态") { store.copyCurrentStateToOthers() }
            }

            Section("图层") {
                TextField("名称", text: binding(\.name, index: i))
                Toggle("在时间上层", isOn: binding(\.foreground, index: i))
                Toggle("隐藏", isOn: binding(\.hidden, index: i))
                if layer.kind == .image {
                    Button("替换图片") { onReplaceImage(layer.id) }
                }
                if layer.kind == .text {
                    TextField("文字内容", text: binding(\.text, index: i), axis: .vertical)
                    LENumberRow(title: "字号", value: binding(\.fontSize, index: i), range: 10...200)
                    ColorPicker("颜色", selection: colorBinding(\.colorHex, index: i))
                }
                if layer.kind == .shape {
                    Toggle("渐变", isOn: binding(\.gradient, index: i))
                    ColorPicker(layer.gradient ? "颜色一" : "颜色", selection: colorBinding(\.colorHex, index: i))
                    if layer.gradient {
                        ColorPicker("颜色二", selection: colorBinding(\.color2Hex, index: i))
                    }
                    LENumberRow(title: "圆角", value: binding(\.cornerRadius, index: i), range: 0...300)
                }
            }

            Section("转场切换") {
                Picker("模式", selection: binding(\.transition, index: i)) {
                    ForEach(LETransition.allCases) { t in Text(t.title).tag(t) }
                }
                .pickerStyle(.segmented)
                if layer.transition == .spring {
                    LENumberRow(title: "弹簧强度", value: binding(\.springStiffness, index: i), range: 50...800)
                    Text("弹簧回弹是触发式动画：位置/大小/旋转不再跟手指走，解锁时自己弹过去。导出后真机效果未验证。")
                        .font(.caption).foregroundStyle(.orange)
                } else if layer.transition == .fade {
                    Text("位置/大小/旋转仍跟手，只有透明度带弹簧淡入淡出。")
                        .font(.caption).foregroundStyle(.secondary)
                } else {
                    Text("全部属性跟手指滑动走，停哪算哪。")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }

        }
    }

    private func colorBinding(_ keyPath: WritableKeyPath<LELayerItem, String>, index: Int) -> Binding<Color> {
        let fallback = store.project.layers[index][keyPath: keyPath]
        return Binding(get: {
                            guard store.project.layers.indices.contains(index) else {
                                return Color(hex: fallback)
                            }
                            return Color(hex: store.project.layers[index][keyPath: keyPath])
                        },
                       set: {
                            guard store.project.layers.indices.contains(index) else { return }
                            store.project.layers[index][keyPath: keyPath] = $0.hexString
                        })
    }
}

struct LENumberRow: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var unit = ""

    var body: some View {
        HStack(spacing: 10) {
            Text(title).frame(width: 44, alignment: .leading)
            Slider(value: $value, in: range)
            TextField("", value: $value, format: .number.precision(.fractionLength(0)))
                .keyboardType(.numbersAndPunctuation)
                .multilineTextAlignment(.trailing)
                .frame(width: 58)
            Stepper("", value: $value, in: range, step: 5)
                .labelsHidden()
            if !unit.isEmpty { Text(unit).foregroundStyle(.secondary) }
        }
    }
}

struct LEExportSheet: View {
    @ObservedObject var store: LEStore
    @Environment(\.dismiss) private var dismiss
    @State private var fileName = ""
    @State private var shareItem: LEShareItem?
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("项目") {
                    TextField("项目名", text: $store.project.name)
                    ColorPicker("背景色", selection: Binding(
                        get: { Color(hex: store.project.bgHex) },
                        set: { store.project.bgHex = $0.hexString }))
                }
                Section("导出文件") {
                    TextField("文件名", text: $fileName)
                    if store.project.layers.contains(where: { $0.transition == .spring && !$0.hidden }) {
                        Text("有图层用了弹簧回弹：导出会给位置/大小/旋转加弹簧，触发式不跟手，真机效果未验证。")
                            .font(.caption).foregroundStyle(.orange)
                    }
                    Button("导出 tendies") { doExport() }
                        .fontWeight(.semibold)
                    if let errorText {
                        Text(errorText).foregroundStyle(.red).font(.caption)
                    }
                }
            }
            .navigationTitle("导出")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("完成") { dismiss() } }
            }
            .onAppear { if fileName.isEmpty { fileName = store.project.name } }
            .sheet(item: $shareItem) { item in
                LEShareSheet(url: item.url)
            }
        }
        .presentationDetents([.medium])
    }

    private func doExport() {
        do {
            shareItem = LEShareItem(url: try TendiesExporter.export(project: store.project, store: store, fileName: fileName))
            errorText = nil
        } catch {
            errorText = error.localizedDescription
        }
    }
}

struct LEShareItem: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}

struct LEShareSheet: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}


/// Live particle preview approximating CAEmitterLayer: deterministic
/// pseudo-random spawns across the layer rect, moving along the emission
/// direction, fading out over the lifetime.
struct LEParticlePreview: View {
    let layer: LELayerItem
    @ObservedObject var store: LEStore
    let scale: Double
    let w: Double
    let h: Double

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            Canvas { ctx, size in
                let t = timeline.date.timeIntervalSinceReferenceDate
                let life = max(0.5, layer.particleLifetime)
                let count = min(280, max(1, Int(layer.birthRate * life)))
                // CA emissionLongitude is y-up; canvas is y-down, so negate.
                let baseAngle = -layer.emissionDirection * Double.pi / 180
                let spread = layer.emissionSpread * Double.pi / 180
                let speed = layer.particleVelocity * scale
                let pSize = max(2, layer.particleSize * scale)
                let color = Color(hex: layer.effectiveParticleColorHex)
                for i in 0..<count {
                    let r1 = frac(sin(Double(i) * 127.1) * 43758.5453)
                    let r2 = frac(sin(Double(i) * 311.7) * 12543.1234)
                    let r3 = frac(sin(Double(i) * 74.7) * 9876.5432)
                    let age = (t + r1 * life).truncatingRemainder(dividingBy: life)
                    let fracLife = age / life
                    let angle = baseAngle + (r3 - 0.5) * spread
                    var x = r1 * size.width + cos(angle) * speed * age
                    var y = r2 * size.height + sin(angle) * speed * age
                    x = x.truncatingRemainder(dividingBy: max(1, size.width))
                    if x < 0 { x += size.width }
                    y = y.truncatingRemainder(dividingBy: max(1, size.height))
                    if y < 0 { y += size.height }
                    let alpha = (1 - fracLife) * min(1, fracLife * 6)
                    let s = pSize * (0.6 + 0.7 * r2)
                    let rect = CGRect(x: x - s / 2, y: y - s / 2, width: s, height: s)
                    if layer.particleSymbol == .custom, let img = store.image(for: layer) {
                        ctx.opacity = alpha
                        ctx.draw(Image(uiImage: img), in: rect)
                        ctx.opacity = 1
                    } else if layer.particleSymbol == .sparkle {
                        ctx.fill(Path(ellipseIn: rect), with: .color(color.opacity(alpha)))
                    } else if let sym = Self.symbolImage(layer.particleSymbol, hex: layer.effectiveParticleColorHex) {
                        // Baked-color bitmap: withTintColor only attaches a
                        // tint attribute that Canvas ignores for template
                        // symbols, rendering them black (cam5 snowflakes).
                        // LEParticleGlyph writes the color into the pixels.
                        ctx.opacity = alpha
                        ctx.draw(Image(uiImage: sym), in: rect)
                        ctx.opacity = 1
                    }
                }
            }
        }
        .frame(width: w, height: h)
    }

    private func frac(_ v: Double) -> Double { v - floor(v) }

    private static var symbolCache: [String: UIImage] = [:]
    static func symbolImage(_ sym: LEParticleSymbol, hex: String) -> UIImage? {
        // Cache key includes the color, so picker changes re-bake at once.
        let key = sym.rawValue + hex.uppercased()
        if let hit = symbolCache[key] { return hit }
        guard let baked = LEParticleGlyph.baked(symbol: sym, color: UIColor(hex: hex), pointSize: 64) else { return nil }
        symbolCache[key] = baked
        return baked
    }
}
