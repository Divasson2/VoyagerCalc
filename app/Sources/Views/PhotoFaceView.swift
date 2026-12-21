// SPDX-License-Identifier: MIT
// Copyright (c) 2026 José González Divassón
//
// PhotoFaceView.swift - the calculator as a product photo (PhotoFace): the photo with its
// LCD glass emptied, the live display drawn over the glass, and an invisible click / tap
// area over every key (PhotoFace.hitRect). A pressed key sinks: the cap is drawn again
// shifted down a little and darkened, over a shadow where it was.

import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Loads the face PNGs shipped in the app bundle (Resources/Faces), cached. Callable from
/// any context (views, tests); the cache is behind a lock.
enum FaceImages {
    #if os(macOS)
    typealias PlatformImage = NSImage
    #else
    typealias PlatformImage = UIImage
    #endif

    private final class Cache: @unchecked Sendable {
        let lock = NSLock()
        var images: [String: PlatformImage] = [:]
    }
    private static let cache = Cache()

    static func image(_ name: String) -> Image? {
        cache.lock.lock(); defer { cache.lock.unlock() }
        if let img = cache.images[name] { return wrap(img) }
        // main bundle (the app), then any loaded bundle (the unit-test bundle for snapshots)
        let bundles = [Bundle.main] + Bundle.allBundles + Bundle.allFrameworks
        for b in bundles {
            if let url = b.url(forResource: name, withExtension: "png") ?? b.url(forResource: name, withExtension: "png", subdirectory: "Faces"),
               let img = PlatformImage(contentsOfFile: url.path) {
                cache.images[name] = img
                return wrap(img)
            }
        }
        return nil
    }

    private static func wrap(_ img: PlatformImage) -> Image {
        #if os(macOS)
        return Image(nsImage: img)
        #else
        return Image(uiImage: img)
        #endif
    }
}

struct PhotoCalculatorFace: View {
    let model: CalculatorModel
    let face: PhotoFace
    let lcd: LCDState
    let pressed: Set<Int>
    var press: (Int) -> Void = { _ in }
    var release: (Int) -> Void = { _ in }
    /// A press on a key's gold / blue legend (nil: the key alone).
    var pressPart: ((Int, KeyPart) -> Void)? = nil
    /// 0.7.9: a click on the model badge (not a key): cycle the model.
    var onBadge: (() -> Void)? = nil
    /// Optional active HP-15C application module overlay.
    var activeModule: CalcModule? = nil

    var body: some View {
        GeometryReader { geo in
            // fit the photo in the space, keeping its aspect, centred
            let scale = min(geo.size.width / face.aspect, geo.size.height)
            let size = CGSize(width: scale * face.aspect, height: scale)
            let origin = CGPoint(x: (geo.size.width - size.width) / 2, y: (geo.size.height - size.height) / 2)
            if let photo = FaceImages.image(face.emptyLCDImageName) {
                ZStack(alignment: .topLeading) {
                    photo.resizable().interpolation(.high)
                        .frame(width: size.width, height: size.height)
                    let l = rect(face.lcd, in: size)
                    if let lift = PhotoCalculatorFace.lcdLift(model: model.id) {
                        // 0.7.1: the LCD background is the photo's glass lifted to a lighter grey (fixed per model, no option), as the
                        // Qt app: screen blend of the lift colour over the glass (rounded 4 % of its height); segments drawn on top.
                        RoundedRectangle(cornerRadius: l.height * 0.04, style: .continuous)
                            .fill(Color(rgb: lift))
                            .frame(width: l.width, height: l.height)
                            .offset(x: l.minX, y: l.minY)
                            .blendMode(.screen)
                            .allowsHitTesting(false)
                    }
                    LCDView(lcd: lcd, model: model, overPhoto: true)
                        .frame(width: l.width, height: l.height)
                        .offset(x: l.minX, y: l.minY)
                        .allowsHitTesting(false)
                    if let mod = activeModule, mod.model == model.id {
                        ModuleOverlayView(model: model, face: face, size: size, module: mod, pressed: pressed)
                            .allowsHitTesting(false)
                    }
                    ForEach(model.keys.filter { pressed.contains($0.code) || ($0.style == .enter && pressed.contains(35)) }) { k in
                        if let r = face.keyRect(k.code) {
                            PressedKey(photo: photo, cap: rect(r, in: size), size: size, blueOverride: (activeModule?.model == model.id ? activeModule?.keyOverride(k.code)?.blueLabel : nil), blueScale: (activeModule?.model == model.id ? CGFloat(activeModule?.blueLabelScale ?? 1.0) : 1.0))
                        }
                    }
                    ForEach(model.keys) { k in
                        if let h = face.hitRect(k.code) {
                            let r = rect(h, in: size)
                            // font scale = a normal (one-row) key's height, so the tall ENTER key's hint
                            // is not twice the size of the others
                            PhotoKeyArea(key: k, unit: rect(face.keyRect(k.style == .enter ? 24 : k.code)
                                                                 ?? face.keyRect(k.code) ?? h, in: size).height,
                                         zones: face.zones(k).map { local($0, area: r, in: size) },
                                         moduleOverride: (activeModule?.model == model.id ? activeModule?.keyOverride(k.code) : nil),
                                         onPress: { part in
                                             if part != .face, let pp = pressPart { pp(k.code, part) } else { press(k.code) }
                                         },
                                         onRelease: { release(k.code) })
                                .frame(width: r.width, height: r.height)
                                .offset(x: r.minX, y: r.minY)
                        }
                    }
                }
                .overlay(alignment: .topLeading) {
                    if let onBadge, let b = face.badge {
                        let r = rect(b, in: size)
                        Color.clear.contentShape(Rectangle())
                            .frame(width: r.width, height: r.height)
                            .offset(x: r.minX, y: r.minY)
                            .onTapGesture { onBadge() }
                            .accessibilityElement()
                            .accessibilityLabel(Text("Switch to the next model"))
                            .accessibilityAddTraits(.isButton)
                    }
                }
                .frame(width: size.width, height: size.height, alignment: .topLeading)
                .offset(x: origin.x, y: origin.y)
            } else {
                // image missing from the bundle: fall back to the drawn face
                CalculatorFace(model: model, lcd: lcd, pressed: pressed, layout: .landscape,
                               press: press, release: release, pressPart: pressPart)
            }
        }
    }

    /// The colour screened over the photo's LCD glass (Qt CalculatorWidget::lcdLift): 15C and 16C 0x666666; nil for the 12C,
    /// which keeps the photo's original glass.
    static func lcdLift(model: Int) -> UInt32? { model == 12 ? nil : 0x666666 }

    /// Screen blend of one 8-bit channel (what `.blendMode(.screen)` does): 1 - (1 - a)(1 - b).
    static func screen(_ a: UInt8, _ b: UInt8) -> UInt8 { UInt8((255 * 255 - (255 - Int(a)) * (255 - Int(b)) + 127) / 255) }

    private func rect(_ r: CGRect, in size: CGSize) -> CGRect {
        CGRect(x: r.minX * size.width, y: r.minY * size.height, width: r.width * size.width, height: r.height * size.height)
    }

    /// Zones (fractions of the image) in the coordinates of the key's area view.
    private func local(_ z: KeyZones, area: CGRect, in size: CGSize) -> KeyZones {
        func l(_ r: CGRect) -> CGRect { rect(r, in: size).offsetBy(dx: -area.minX, dy: -area.minY) }
        return KeyZones(face: l(z.face), f: z.f.map(l), g: z.g.map(l))
    }
}

/// A pressed key: shadow where the cap was, the cap itself shifted down and darkened.
private struct ModuleOverlayView: View {
    let model: CalculatorModel
    let face: PhotoFace
    let size: CGSize
    let module: CalcModule
    let pressed: Set<Int>

    private func rect(_ r: CGRect) -> CGRect {
        CGRect(x: r.minX * size.width, y: r.minY * size.height, width: r.width * size.width, height: r.height * size.height)
    }

    var body: some View {
        let keys = model.keys.filter { $0.code != 35 && face.keyRect($0.code) != nil }
        let capH = face.keyRect(24).map { rect($0).height } ?? (size.height * 0.085)
        let colPitch: CGFloat = {
            if let r0 = face.keyRect(0), let r1 = face.keyRect(1) {
                return rect(r1).midX - rect(r0).midX
            }
            return capH * 1.4
        }()
        let bounds: CGRect = {
            var minX = CGFloat.greatestFiniteMagnitude
            var minY = CGFloat.greatestFiniteMagnitude
            var maxX: CGFloat = 0
            var maxY: CGFloat = 0
            for k in keys {
                guard let kr = face.keyRect(k.code) else { continue }
                let cap = rect(kr)
                minX = min(minX, cap.minX)
                maxX = max(maxX, cap.maxX)
                maxY = max(maxY, cap.maxY)
                if let z = face.zones(k), let fz = z.f {
                    minY = min(minY, rect(fz).minY)
                } else {
                    minY = min(minY, cap.minY)
                }
            }
            let padX = capH * 0.34, padTop = capH * 0.10, padBot = capH * 0.50
            return CGRect(x: minX - padX, y: minY - padTop, width: (maxX - minX) + 2 * padX, height: (maxY - minY) + padTop + padBot)
        }()
        let plateR = capH * 0.14
        let capR = capH * 0.10

        ZStack(alignment: .topLeading) {
            // 1) Matte-black silicone overlay sheet with crisp cutouts around every keycap
            Canvas { ctx, _ in
                var sheet = Path()
                sheet.addRoundedRect(in: bounds, cornerSize: CGSize(width: plateR, height: plateR))
                for k in keys {
                    if let kr = face.keyRect(k.code) {
                        let cap = rect(kr).insetBy(dx: -1, dy: -1)
                        sheet.addRoundedRect(in: cap, cornerSize: CGSize(width: capR, height: capR))
                    }
                }
                ctx.fill(sheet, with: .color(Color(red: 0x1C/255, green: 0x1D/255, blue: 0x20/255, opacity: 0.965)), style: FillStyle(eoFill: true))
                ctx.stroke(Path(roundedRect: bounds, cornerRadius: plateR),
                           with: .color(Color(red: 0x38/255, green: 0x3A/255, blue: 0x3E/255)),
                           lineWidth: max(1, capH * 0.02))
                for k in keys {
                    if let kr = face.keyRect(k.code) {
                        let cap = rect(kr).insetBy(dx: -1, dy: -1)
                        ctx.stroke(Path(roundedRect: cap, cornerRadius: capR),
                                   with: .color(Color(red: 0x0D/255, green: 0x0E/255, blue: 0x10/255)),
                                   lineWidth: max(1, capH * 0.02))
                    }
                }
                // 2) CLEAR bracket over keys 21..24
                if let k21 = model.key(code: 21), let k24 = model.key(code: 24),
                   let z21 = face.zones(k21)?.f, let r21 = face.keyRect(21), let r24 = face.keyRect(24) {
                    let yLine = rect(z21).minY + capH * 0.08
                    let xL = rect(r21).minX + capH * 0.04
                    let xR = rect(r24).maxX - capH * 0.04
                    let mid = (xL + xR) * 0.5
                    let gap = capH * 0.52
                    var br = Path()
                    br.move(to: CGPoint(x: xL, y: yLine + capH * 0.08))
                    br.addLine(to: CGPoint(x: xL, y: yLine))
                    br.addLine(to: CGPoint(x: mid - gap, y: yLine))
                    br.move(to: CGPoint(x: mid + gap, y: yLine))
                    br.addLine(to: CGPoint(x: xR, y: yLine))
                    br.addLine(to: CGPoint(x: xR, y: yLine + capH * 0.08))
                    ctx.stroke(br, with: .color(Color(white: 0.85)), lineWidth: max(1, capH * 0.022))
                }
            }
            .frame(width: size.width, height: size.height)

            // CLEAR bracket text
            if let k21 = model.key(code: 21), let z21 = face.zones(k21)?.f,
               let r21 = face.keyRect(21), let r24 = face.keyRect(24) {
                let yLine = rect(z21).minY + capH * 0.08
                let mid = (rect(r21).minX + rect(r24).maxX) * 0.5
                Text("CLEAR")
                    .font(.system(size: max(6, capH * 0.17), weight: .bold))
                    .foregroundColor(Color(white: 0.88))
                    .frame(width: capH * 1.1, height: capH * 0.28)
                    .position(x: mid, y: yLine)
            }

            // 3) Yellow labels above keycaps (module overrides + standard HP-15C labels)
            ForEach(keys) { k in
                let ov = module.keyOverride(k.code)
                let isOverride = (ov?.yellowLabel.isEmpty == false)
                let yText = isOverride ? ov!.yellowLabel : k.f
                if !yText.isEmpty, let fz = face.zones(k)?.f {
                    let fBox = rect(fz)
                    let topPad = (k.code >= 21 && k.code <= 24) ? capH * 0.16 : capH * 0.04
                    let w = colPitch * 0.94
                    let h = max(8, fBox.height - topPad)
                    Text(yText)
                        .font(.system(size: max(7, capH * 0.26), weight: .bold))
                        .foregroundColor(isOverride ? Color(rgb: 0xF6D55C) : Color(rgb: 0xDFB858))
                        .lineLimit(1)
                        .minimumScaleFactor(0.45)
                        .frame(width: w, height: h, alignment: .center)
                        .offset(x: fBox.midX - w / 2, y: fBox.minY + topPad)
                }
            }

            // 4) Custom blue labels on overridden keycap lower bevels
            ForEach(keys) { k in
                if !pressed.contains(k.code), let ov = module.keyOverride(k.code), !ov.blueLabel.isEmpty, let kr = face.keyRect(k.code) {
                    let cap = rect(kr)
                    let gH = capH * 0.30
                    let bevel = CGRect(x: cap.minX + cap.width * 0.04, y: cap.maxY - gH, width: cap.width * 0.92, height: gH - cap.height * 0.03)
                    let twoLine = ov.blueLabel.contains("\n")
                    ZStack {
                        RoundedRectangle(cornerRadius: capR * 0.45, style: .continuous)
                            .fill(Color(red: 0x1C/255, green: 0x1D/255, blue: 0x20/255))
                        Text(ov.blueLabel)
                            .font(.system(size: max(6, bevel.height * (twoLine ? 0.36 : 0.45) * CGFloat(module.blueLabelScale)), weight: .bold))
                            .foregroundColor(Color(rgb: 0x6AC3F0))
                            .multilineTextAlignment(.center)
                            .lineLimit(twoLine ? 2 : 1)
                            .minimumScaleFactor(0.45)
                            .padding(.horizontal, 1)
                    }
                    .frame(width: bevel.width, height: bevel.height)
                    .offset(x: bevel.minX, y: bevel.minY)
                }
            }

            // 5) Bottom-left overlay title
            if !module.overlayTitle.isEmpty {
                Text(module.overlayTitle)
                    .font(.system(size: max(8, capH * 0.22), weight: .regular))
                    .foregroundColor(Color(white: 0.82))
                    .frame(width: colPitch * 3.0, height: capH * 0.36, alignment: .leading)
                    .offset(x: bounds.minX + capH * 0.20, y: bounds.maxY - capH * 0.42)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }
}

private struct PressedKey: View {
    let photo: Image
    let cap: CGRect
    let size: CGSize
    var blueOverride: String? = nil
    var blueScale: CGFloat = 1.0

    var body: some View {
        let dy = max(1, cap.height * 0.045)
        let corner = min(cap.width, cap.height) * 0.08
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .fill(Color.black.opacity(0.55))
                .frame(width: cap.width, height: cap.height)
                .offset(x: cap.minX, y: cap.minY)
            photo.resizable().interpolation(.high)
                .frame(width: size.width, height: size.height)
                .offset(y: dy)
                .mask(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: corner, style: .continuous)
                        .frame(width: cap.width, height: cap.height - dy)
                        .offset(x: cap.minX, y: cap.minY + dy)
                }
                .brightness(-0.12)
            if let bl = blueOverride, !bl.isEmpty {
                let gH = cap.height * 0.30
                let bevel = CGRect(x: cap.minX + cap.width * 0.04, y: cap.maxY - gH + dy, width: cap.width * 0.92, height: gH - cap.height * 0.03)
                let twoLine = bl.contains("\n")
                ZStack {
                    RoundedRectangle(cornerRadius: corner * 0.45, style: .continuous)
                        .fill(Color(red: 0x1C/255, green: 0x1D/255, blue: 0x20/255))
                    Text(bl)
                        .font(.system(size: max(6, bevel.height * (twoLine ? 0.36 : 0.45) * blueScale), weight: .bold))
                        .foregroundColor(Color(rgb: 0x6AC3F0))
                        .multilineTextAlignment(.center)
                        .lineLimit(twoLine ? 2 : 1)
                        .minimumScaleFactor(0.45)
                }
                .frame(width: bevel.width, height: bevel.height)
                .offset(x: bevel.minX, y: bevel.minY)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .allowsHitTesting(false)
    }
}

/// Invisible click / tap area of one key, held for as long as the button / finger is.
private struct PhotoKeyArea: View {
    let key: KeySpec
    let unit: CGFloat
    /// The key's gold / cap / blue zones, in this view's coordinates.
    var zones: KeyZones? = nil
    var moduleOverride: ModuleKeyOverride? = nil
    let onPress: (KeyPart) -> Void
    let onRelease: () -> Void

    @State private var touching = false
    @State private var hovering = false
    @State private var hoverPart: KeyPart?
    @AppStorage(KeyHelp.defaultsKey) private var showKeyHelp = false
    @AppStorage(AppModelKeys.legendClicks) private var legendClicks = true
    @Environment(\.latchedKeys) private var latched

    var body: some View {
        Color.clear
            .contentShape(Rectangle())
            .overlay(alignment: .topLeading) {
                // a subtle highlight on the legend under the pointer
                if let p = hoverPart, p != .face, isPartClickable(p), let r = zones?.rect(p) {
                    LegendHighlight(color: p == .fLabel ? Color(rgb: 0xE3A63A) : Color(rgb: 0x5DA9E8),
                                    corner: unit * 0.08, height: r.height)
                        .frame(width: r.width, height: r.height)
                        .offset(x: r.minX, y: r.minY)
                        .allowsHitTesting(false)
                }
            }
            .overlay(alignment: .top) {
                // the keyboard shortcut, over the cap (not over the legends)
                if showKeyHelp, hovering, !legendClicks || hoverPart == nil || hoverPart == .face, !key.shortcuts.isEmpty {
                    Text(key.shortcutHint)
                        .font(.system(size: max(8, unit * 0.2), weight: .bold, design: .rounded))
                        .padding(.horizontal, 3).padding(.vertical, 1)
                        .background(Capsule().fill(Color.black.opacity(0.75)))
                        .foregroundColor(.white)
                        .offset(y: zones?.face.minY ?? 0)
                        .allowsHitTesting(false)
                }
            }
            .overlay {
                if latched.contains(key.code) || (key.style == .enter && latched.contains(25)) {
                    RoundedRectangle(cornerRadius: unit * 0.12, style: .continuous)
                        .stroke(Color(rgb: 0xE3A63A), lineWidth: max(1.5, unit * 0.07))
                        .allowsHitTesting(false)
                }
            }
            .modifier(KeyPressGesture(code: key.code, touching: $touching,
                                      onPress: { p in
                                          let part = zones?.part(at: p) ?? .face
                                          onPress(isPartClickable(part) ? part : .face)
                                      }, onRelease: onRelease))
            #if os(macOS)
            .onContinuousHover { phase in
                switch phase {
                case .active(let p): hovering = true; hoverPart = zones?.part(at: p)
                case .ended: hovering = false; hoverPart = nil
                }
            }
            #endif
            .help(showKeyHelp ? helpText : "")
            .accessibilityElement()
            .accessibilityLabel(Text(accessibilityName))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { onPress(.face); onRelease() }
    }

    private func isPartClickable(_ part: KeyPart) -> Bool {
        switch part {
        case .face: return true
        case .fLabel: return legendClicks || (moduleOverride?.yellowAction.isEmpty == false)
        case .gLabel: return legendClicks || (moduleOverride?.blueAction.isEmpty == false)
        }
    }

    private var helpText: String {
        var t = key.shortcutHelp
        if let y = moduleOverride?.yellowLabel, !y.isEmpty { t += " — module yellow: \(y)" }
        else if !key.f.isEmpty { t += " — gold legend: f \(key.f)" }
        if let b = moduleOverride?.blueLabel, !b.isEmpty { t += " — module blue: \(b.replacingOccurrences(of: "\n", with: " "))" }
        else if !key.g.isEmpty { t += " — blue legend: g \(key.g)" }
        return t
    }

    private var accessibilityName: String {
        var parts = [key.face]
        if !key.f.isEmpty { parts.append("f \(key.f)") }
        if !key.g.isEmpty { parts.append("g \(key.g)") }
        return parts.joined(separator: ", ")
    }
}
