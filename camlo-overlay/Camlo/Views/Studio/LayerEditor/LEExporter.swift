//
//  LEExporter.swift
//  Camlo · 开幕 — 自由图层编辑器（并入自 von 的图层编辑器，GPL-3.0）
//

import UIKit

// Export follows the verified CAPlayground-spec packaging used by
// makima-tendies/build17.py: 430x932pt canvas, geometryFlipped=0,
// y measured from the bottom, Sleep/Locked/Unlock LKState values for
// position/bounds/rotation/opacity, and NO CASpringAnimation on
// position/bounds/rotation so PosterBoard scrubs with swipe progress.
enum TendiesExporter {
    static let pw = 430.0
    static let ph = 932.0
    static let desc = "descriptors/09E9B685-7456-4856-9C10-47DF26B76C33"
    static let contents = desc + "/versions/1/contents"
    static let wp = "7400.WWDC_2022-390w-844h@3x~iphone.wallpaper"
    static let bgCA = "7400.WWDC_2022_Background-390w-844h@3x~iphone.ca"
    static let fgCA = "7400.WWDC_2022_Floating-390w-844h@3x~iphone.ca"

    static func export(project: LEProject, store: LEStore, fileName: String) throws -> URL {
        // Hidden layers and switched-off particle layers export nothing.
        let visible = project.layers.filter { !$0.hidden && !($0.kind == .emitter && !$0.emitterEnabled) }
        let bgLayers = visible.filter { !$0.foreground }
        let fgLayers = visible.filter { $0.foreground }

        var files: [(String, Data)] = []
        let bg = try caml(layers: bgLayers, project: project, store: store,
                          background: true, files: &files, caName: bgCA)
        let fg = try caml(layers: fgLayers, project: project, store: store,
                          background: false, files: &files, caName: fgCA)

        files.append(("\(desc)/com.apple.posterkit.provider.descriptor.identifier", Data("7400".utf8)))
        files.append(("\(desc)/com.apple.posterkit.role.identifier", Data("PRPosterRoleLockScreen".utf8)))
        files.append(("\(desc)/providerInfo.plist",
                      Data(base64Encoded: "YnBsaXN0MDDUAQIDBAUGICNZJGFyY2hpdmVyWCRvYmplY3RzVCR0b3BYJHZlcnNpb25fEA9OU0tleWVkQXJjaGl2ZXKmBwgREhYcVSRudWxs0wkKCwwND1YkY2xhc3NXTlMua2V5c1pOUy5vYmplY3RzgAWhDoACoRCAA18QHGtDb25maWd1cmF0aW9uTGFzdFVzZURhdGVLZXnSCRMUFVdOUy50aW1lgAQjQceC+EAAAADSFxgZGlgkY2xhc3NuYW1lohobVk5TRGF0ZVhOU09iamVjdNIXGB0eox4fG18QE05TTXV0YWJsZURpY3Rpb25hcnlcTlNEaWN0aW9uYXJ50SEiVHJvb3SAARIAAYagAAgAEQAbACQAKQAyAEQASwBRAFgAXwBnAHIAdAB2AHgAegB8AJsAoACoAKoAswC4AMEAzADPANYA3wDkAOgA/gELAQ4BEwEVAAAAAAAAAgEAAAAAAAAAJAAAAAAAAAAAAAAAAAAAARo=") ?? Data()))
        files.append(("\(contents)/com.apple.posterkit.provider.contents.userInfo",
                      Data(base64Encoded: "YnBsaXN0MDDTAQIDBAUGXxAacG9zdGVyRW52aXJvbm1lbnRPdmVycmlkZXNfEB13YWxscGFwZXJSZXByZXNlbnRpbmdGaWxlTmFtZV8QH3dhbGxwYXBlclJlcHJlc2VudGluZ0lkZW50aWZpZXJCe31fECw3NDAwLldXRENfMjAyMi0zOTB3LTg0NGhAM3h+aXBob25lLndhbGxwYXBlclQ3NDAwCA8sTG5xoAAAAAAAAAEBAAAAAAAAAAcAAAAAAAAAAAAAAAAAAACl") ?? Data()))
        files.append(("\(contents)/\(wp)/Wallpaper.plist", Data(wallpaperPlist.utf8)))
        files.append(("\(contents)/\(wp)/\(bgCA)/main.caml", Data(bg.utf8)))
        files.append(("\(contents)/\(wp)/\(bgCA)/index.xml", Data(indexXML.utf8)))
        files.append(("\(contents)/\(wp)/\(bgCA)/assetManifest.caml", Data(manifest.utf8)))
        files.append(("\(contents)/\(wp)/\(fgCA)/main.caml", Data(fg.utf8)))
        files.append(("\(contents)/\(wp)/\(fgCA)/index.xml", Data(indexXML.utf8)))
        files.append(("\(contents)/\(wp)/\(fgCA)/assetManifest.caml", Data(manifest.utf8)))

        let safe = fileName.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = (safe.isEmpty ? "wallpaper" : safe) + ".tendies"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        try ZipWriter.write(files: files, to: url)
        return url
    }

    static let indexXML = """
    <?xml version="1.0" encoding="UTF-8"?>
    <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
    <plist version="1.0">
    <dict>
      <key>rootDocument</key>
      <string>main.caml</string>
    </dict>
    </plist>
    """

    static let manifest = """
    <?xml version="1.0" encoding="UTF-8"?>

    <caml xmlns="http://www.apple.com/CoreAnimation/1.0">
      <MicaAssetManifest>
        <modules type="NSArray"/>
      </MicaAssetManifest>
    </caml>
    """

    static let wallpaperPlist = """
    <?xml version="1.0" encoding="UTF-8"?>
    <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
    <plist version="1.0">
    <dict>
    \t<key>appearanceAware</key>
    \t<false/>
    \t<key>assets</key>
    \t<dict>
    \t\t<key>lockAndHome</key>
    \t\t<dict>
    \t\t\t<key>default</key>
    \t\t\t<dict>
    \t\t\t\t<key>backgroundAnimationFileName</key>
    \t\t\t\t<string>\(bgCA)</string>
    \t\t\t\t<key>floatingAnimationFileNameKey</key>
    \t\t\t\t<string>\(fgCA)</string>
    \t\t\t\t<key>identifier</key>
    \t\t\t\t<integer>7400</integer>
    \t\t\t\t<key>name</key>
    \t\t\t\t<string>WWDC_2022</string>
    \t\t\t\t<key>type</key>
    \t\t\t\t<string>LayeredAnimation</string>
    \t\t\t</dict>
    \t\t</dict>
    \t</dict>
    \t<key>family</key>
    \t<string>WWDC_2022</string>
    \t<key>identifier</key>
    \t<integer>7400</integer>
    \t<key>logicalScreenClass</key>
    \t<string>390w-844h@3x~iphone</string>
    \t<key>name</key>
    \t<string>WWDC_2022</string>
    \t<key>version</key>
    \t<integer>1</integer>
    </dict>
    </plist>
    """

    static func esc(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;")
         .replacingOccurrences(of: "<", with: "&lt;")
         .replacingOccurrences(of: ">", with: "&gt;")
         .replacingOccurrences(of: "\"", with: "&quot;")
    }

    static func caml(layers: [LELayerItem], project: LEProject, store: LEStore,
                     background: Bool, files: inout [(String, Data)], caName: String) throws -> String {
        var body = ""
        var spec: [(String, LELayerItem)] = []
        if background {
            let rgb = UIColor(hex: project.bgHex).rgbString
            body += "<CALayer id=\"lebackground\" name=\"Background\" bounds=\"0 0 430 932\" position=\"215 466\" zPosition=\"0\" opacity=\"1\" transform.rotation.z=\"0\" transform.rotation.x=\"0\" transform.rotation.y=\"0\" transform=\"rotate(0deg) rotate(0deg, 0, 1, 0) rotate(0deg, 1, 0, 0)\" backgroundColor=\"\(rgb)\" cornerRadius=\"0\" allowsEdgeAntialiasing=\"1\" allowsGroupOpacity=\"1\" contentsFormat=\"RGBA8\" cornerCurve=\"circular\"/>"
        }
        for (idx, layer) in layers.enumerated() {
            let lid = "le" + layer.id.uuidString.replacingOccurrences(of: "-", with: "").lowercased()
            let asset = "layer\(idx).png"
            let png = try renderAsset(layer: layer, store: store)
            files.append(("\(contents)/\(wp)/\(caName)/assets/\(asset)", png))
            let st = layer.locked
            let rotDeg = -st.rotation
            let rotRad = rotDeg * Double.pi / 180
            if layer.kind == .emitter {
                body += emitterCAML(layer: layer, lid: lid, asset: asset, st: st, rotDeg: rotDeg, rotRad: rotRad)
            } else {
                body += "<CALayer id=\"\(lid)\" name=\"\(esc(layer.name))\" bounds=\"0 0 \(Int(st.w.rounded())) \(Int(st.h.rounded()))\" position=\"\(Int(st.x.rounded())) \(Int((ph - st.y).rounded()))\" zPosition=\"0\" opacity=\"1\" transform.rotation.z=\"\(String(format: "%.5f", rotRad))\" transform.rotation.x=\"0\" transform.rotation.y=\"0\" transform=\"rotate(\(String(format: "%.3f", rotDeg))deg) rotate(0deg, 0, 1, 0) rotate(0deg, 1, 0, 0)\" cornerRadius=\"0\" allowsEdgeAntialiasing=\"1\" allowsGroupOpacity=\"1\" contentsFormat=\"RGBA8\" cornerCurve=\"circular\"><contents><CGImage src=\"assets/\(asset)\"/></contents></CALayer>"
            }
            spec.append((lid, layer))
        }

        var states = "<states>"
        for s in [LEEditState.locked, .unlock, .sleep] {
            states += "<LKState name=\"\(s.camlName)\"><elements>"
            for (lid, layer) in spec {
                let st = layer.state(s)
                let rotRad = -st.rotation * Double.pi / 180
                let vals: [(String, String, String)] = [
                    ("position.x", "\(Int(st.x.rounded()))", "integer"),
                    ("position.y", "\(Int((ph - st.y).rounded()))", "integer"),
                    ("bounds.size.width", "\(Int(st.w.rounded()))", "integer"),
                    ("bounds.size.height", "\(Int(st.h.rounded()))", "integer"),
                    ("transform.rotation.z", String(format: "%.5f", rotRad), "real"),
                    ("opacity", String(format: "%.3f", st.opacity), "real"),
                ]
                for (kp, v, t) in vals {
                    states += "<LKStateSetValue targetId=\"\(lid)\" keyPath=\"\(kp)\"><value type=\"\(t)\" value=\"\(v)\"/></LKStateSetValue>"
                }
            }
            states += "</elements></LKState>"
        }
        states += "</states><stateTransitions>"
        // follow: no animation elements, PosterBoard scrubs with the finger.
        // fade: CASpringAnimation on opacity only (CAPlayground tendies path
        //       restricts springs to opacity/cornerRadius/zPosition).
        // spring: springs also on geometry = triggered bounce, not scrubbed.
        for (from, to) in [("*", "Unlock"), ("Unlock", "*"), ("*", "Locked"),
                           ("Locked", "*"), ("*", "Sleep"), ("Sleep", "*")] {
            var els = ""
            for (lid, layer) in spec where layer.transition != .follow {
                let keyPaths = layer.transition == .fade
                    ? ["opacity"]
                    : ["position.x", "position.y", "bounds.size.width",
                       "bounds.size.height", "transform.rotation.z", "opacity"]
                let stiffness = layer.transition == .fade ? 300.0 : layer.springStiffness
                for kp in keyPaths {
                    els += "<LKStateTransitionElement targetId=\"\(lid)\" key=\"\(kp)\"><animation type=\"CASpringAnimation\" damping=\"50\" mass=\"2\" stiffness=\"\(Int(stiffness))\" velocity=\"0\" duration=\"0.8\" fillMode=\"backwards\" keyPath=\"\(kp)\" mica_autorecalculatesDuration=\"1\"/></LKStateTransitionElement>"
                }
            }
            states += "<LKStateTransition fromState=\"\(from)\" toState=\"\(to)\"><elements>\(els)</elements></LKStateTransition>"
        }
        states += "</stateTransitions>"

        let rootBG = background ? " backgroundColor=\"\(UIColor(hex: project.bgHex).rgbString)\"" : ""
        return """
        <?xml version="1.0" encoding="UTF-8"?>
        <caml xmlns="http://www.apple.com/CoreAnimation/1.0">
        <CALayer id="__capRootLayer__" name="CAPlayground Root Layer" bounds="0 0 430 932" position="215 466" zPosition="0" geometryFlipped="0" opacity="1" transform.rotation.z="0" transform.rotation.x="0" transform.rotation.y="0" transform="rotate(0deg) rotate(0deg, 0, 1, 0) rotate(0deg, 1, 0, 0)" cornerRadius="0" allowsEdgeAntialiasing="1" allowsGroupOpacity="1" contentsFormat="RGBA8" cornerCurve="circular">
        <sublayers>
        <CALayer id="leroot" name="Root Layer" bounds="0 0 430 932" position="215 466" zPosition="0" geometryFlipped="0" opacity="1" transform.rotation.z="0" transform.rotation.x="0" transform.rotation.y="0" transform="rotate(0deg) rotate(0deg, 0, 1, 0) rotate(0deg, 1, 0, 0)"\(rootBG) cornerRadius="0" allowsEdgeAntialiasing="1" allowsGroupOpacity="1" contentsFormat="RGBA8" cornerCurve="circular">
        <sublayers>
        \(body)
        </sublayers>
        </CALayer>
        </sublayers>
        <modules/>
        \(states)
        </CALayer>
        </caml>
        """
    }

    static func renderAsset(layer: LELayerItem, store: LEStore) throws -> Data {
        let isEmitter = layer.kind == .emitter
        let maxW = isEmitter ? 32.0 : max(layer.sleep.w, layer.locked.w, layer.unlock.w)
        let maxH = isEmitter ? 32.0 : max(layer.sleep.h, layer.locked.h, layer.unlock.h)
        let scale = 3.0
        let targetW = max(2.0, min(1800.0, maxW * scale))
        let targetH = max(2.0, min(2796.0, maxH * scale))
        let size = CGSize(width: targetW, height: targetH)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let img = renderer.image { ctx in
            let rect = CGRect(origin: .zero, size: size)
            switch layer.kind {
            case .image:
                if let src = store.image(for: layer) {
                    src.draw(in: rect)
                } else {
                    UIColor.gray.setFill(); ctx.fill(rect)
                }
            case .text:
                let fontScale = targetW / max(1, maxW)
                let font = UIFont.systemFont(ofSize: CGFloat(layer.fontSize * fontScale), weight: .bold)
                let para = NSMutableParagraphStyle()
                para.alignment = .center
                para.lineBreakMode = .byWordWrapping
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: font,
                    .foregroundColor: UIColor(hex: layer.colorHex),
                    .paragraphStyle: para,
                ]
                let text = layer.text as NSString
                let bounds = text.boundingRect(with: CGSize(width: rect.width, height: rect.height),
                                               options: [.usesLineFragmentOrigin, .usesFontLeading],
                                               attributes: attrs, context: nil)
                let drawRect = CGRect(x: 0, y: (rect.height - bounds.height) / 2,
                                      width: rect.width, height: bounds.height)
                text.draw(in: drawRect, withAttributes: attrs)
            case .emitter:
                if layer.particleSymbol == .custom, let src = store.image(for: layer) {
                    src.draw(in: rect)
                } else if layer.particleSymbol == .sparkle {
                    // 光点 is a filled dot in preview; export the same dot
                    // (white, tinted by the cell color), not a sparkle glyph.
                    UIColor.white.setFill()
                    UIBezierPath(ovalIn: rect.insetBy(dx: rect.width * 0.08, dy: rect.height * 0.08)).fill()
                } else {
                    // Baked white glyph (cell color tints it). withTintColor
                    // alone can leave black pixels, and black multiplied by
                    // the cell color stays black in the exported wallpaper.
                    if let tinted = LEParticleGlyph.baked(symbol: layer.particleSymbol, color: .white,
                                                          pointSize: min(targetW, targetH) * 0.9) {
                        let sz = tinted.size
                        let r = CGRect(x: (rect.width - sz.width) / 2, y: (rect.height - sz.height) / 2,
                                       width: sz.width, height: sz.height)
                        tinted.draw(in: r)
                    } else {
                        UIColor.white.setFill()
                        UIBezierPath(ovalIn: rect.insetBy(dx: rect.width * 0.2, dy: rect.height * 0.2)).fill()
                    }
                }
            case .shape:
                let radius = CGFloat(layer.cornerRadius * targetW / max(1, maxW))
                let path = UIBezierPath(roundedRect: rect, cornerRadius: radius)
                if layer.gradient {
                    ctx.cgContext.saveGState()
                    path.addClip()
                    let colors = [UIColor(hex: layer.colorHex).cgColor,
                                  UIColor(hex: layer.color2Hex).cgColor] as CFArray
                    if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                             colors: colors, locations: [0, 1]) {
                        ctx.cgContext.drawLinearGradient(grad, start: .zero,
                                                         end: CGPoint(x: rect.width, y: rect.height),
                                                         options: [])
                    }
                    ctx.cgContext.restoreGState()
                } else {
                    UIColor(hex: layer.colorHex).setFill()
                    path.fill()
                }
            }
        }
        guard let png = img.pngData() else {
            throw NSError(domain: "LayerEditor", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "图层渲染失败"])
        }
        return png
    }
}

enum ZipWriter {
    static func write(files: [(String, Data)], to url: URL) throws {
        var out = Data()
        var central = Data()
        for (name, data) in files {
            let nameData = Data(name.utf8)
            let crc = crc32(data)
            let offset = out.count
            out.append(le32(0x04034b50))
            out.append(le16(20)); out.append(le16(0x0800))
            out.append(le16(0)); out.append(le16(0)); out.append(le16(0))
            out.append(le32(crc))
            out.append(le32(UInt32(data.count)))
            out.append(le32(UInt32(data.count)))
            out.append(le16(UInt16(nameData.count)))
            out.append(le16(0))
            out.append(nameData)
            out.append(data)

            central.append(le32(0x02014b50))
            central.append(le16(20)); central.append(le16(20))
            central.append(le16(0x0800)); central.append(le16(0))
            central.append(le16(0)); central.append(le16(0))
            central.append(le32(crc))
            central.append(le32(UInt32(data.count)))
            central.append(le32(UInt32(data.count)))
            central.append(le16(UInt16(nameData.count)))
            central.append(le16(0)); central.append(le16(0)); central.append(le16(0))
            central.append(le16(0)); central.append(le32(0))
            central.append(le32(UInt32(offset)))
            central.append(nameData)
        }
        let centralOffset = out.count
        out.append(central)
        out.append(le32(0x06054b50))
        out.append(le16(0)); out.append(le16(0))
        out.append(le16(UInt16(files.count)))
        out.append(le16(UInt16(files.count)))
        out.append(le32(UInt32(central.count)))
        out.append(le32(UInt32(centralOffset)))
        out.append(le16(0))
        try out.write(to: url, options: .atomic)
    }

    static func le16(_ v: UInt16) -> Data { withUnsafeBytes(of: v.littleEndian) { Data($0) } }
    static func le32(_ v: UInt32) -> Data { withUnsafeBytes(of: v.littleEndian) { Data($0) } }

    static func crc32(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFF_FFFF
        for byte in data {
            crc ^= UInt32(byte)
            for _ in 0..<8 {
                crc = (crc >> 1) ^ (0xEDB8_8320 & (0 &- (crc & 1)))
            }
        }
        return crc ^ 0xFFFF_FFFF
    }
}


extension TendiesExporter {
    // CAEmitterLayer serialization follows CAPlayground serializeLayer.ts:
    // emitterPosition/emitterSize/emitterShape/emitterMode/renderMode/birthRate
    // attributes plus <emitterCells><CAEmitterCell ...><contents><CGImage/></contents>.
    // Angles are radians in CAML. PosterBoard support is NOT device-verified.
    static func emitterCAML(layer: LELayerItem, lid: String, asset: String,
                            st: LELayerState, rotDeg: Double, rotRad: Double) -> String {
        func rad(_ d: Double) -> String { String(format: "%.5f", d * Double.pi / 180) }
        func num(_ v: Double) -> String { String(format: "%.4g", v) }
        let w = Int(st.w.rounded()), h = Int(st.h.rounded())
        // Custom images keep their own colors; symbol/dot assets are white
        // and take the particle color from the cell.
        let rgb = layer.particleSymbol == .custom ? "1 1 1" : UIColor(hex: layer.effectiveParticleColorHex).rgbString
        let cellScale = max(0.02, layer.particleSize / 96.0)
        let alphaSpeed = -1.0 / max(0.5, layer.particleLifetime)
        return "<CAEmitterLayer id=\"\(lid)\" name=\"\(esc(layer.name))\" bounds=\"0 0 \(w) \(h)\" position=\"\(Int(st.x.rounded())) \(Int((ph - st.y).rounded()))\" zPosition=\"0\" opacity=\"1\" transform.rotation.z=\"\(String(format: "%.5f", rotRad))\" transform.rotation.x=\"0\" transform.rotation.y=\"0\" transform=\"rotate(\(String(format: "%.3f", rotDeg))deg) rotate(0deg, 0, 1, 0) rotate(0deg, 1, 0, 0)\" cornerRadius=\"0\" allowsEdgeAntialiasing=\"1\" allowsGroupOpacity=\"1\" contentsFormat=\"RGBA8\" cornerCurve=\"circular\" emitterPosition=\"\(w / 2) \(h / 2)\" emitterSize=\"\(w) \(h)\" emitterShape=\"rectangle\" emitterMode=\"volume\" renderMode=\"additive\" birthRate=\"1\"><emitterCells><CAEmitterCell id=\"\(lid)cell\" name=\"Cell 1\" color=\"\(rgb)\" contentsScale=\"3\" birthRate=\"\(num(layer.birthRate))\" lifetime=\"\(num(layer.particleLifetime))\" velocity=\"\(num(layer.particleVelocity))\" emissionRange=\"\(rad(layer.emissionSpread))\" emissionLongitude=\"\(rad(layer.emissionDirection))\" emissionLatitude=\"0\" scale=\"\(num(cellScale))\" scaleRange=\"\(num(cellScale * 0.5))\" scaleSpeed=\"0\" alphaRange=\"0.3\" alphaSpeed=\"\(num(alphaSpeed))\" spin=\"0\" spinRange=\"\(rad(30))\" xAcceleration=\"0\" yAcceleration=\"0\" redRange=\"0\" greenRange=\"0\" blueRange=\"0\" redSpeed=\"0\" greenSpeed=\"0\" blueSpeed=\"0\"><contents><CGImage src=\"assets/\(asset)\"/></contents></CAEmitterCell></emitterCells></CAEmitterLayer>"
    }
}
