import SwiftUI

/// sRGB colour from 0...255 values, local to the street files.
func streetRGB(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) -> Color {
    return Color(.sRGB, red: r / 255, green: g / 255, blue: b / 255, opacity: a)
}

/// Five-pointed star (street.js `star5`, inner radius half the outer).
struct StreetStarShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let cx: CGFloat = rect.midX
        let cy: CGFloat = rect.midY
        let r: CGFloat = min(rect.width, rect.height) / 2
        for i in 0..<10 {
            let q: CGFloat = (i % 2 == 1) ? r * 0.5 : r
            let a: Double = -Double.pi / 2 + Double(i) * Double.pi / 5
            let point = CGPoint(x: cx + CGFloat(cos(a)) * q, y: cy + CGFloat(sin(a)) * q)
            if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }
}

/// Outline of a house for the building site: straight walls with a gable roof on top.
/// `roofFraction` is the share of the height taken by the roof. Bottom corners slightly rounded.
struct StreetPlotOutlineShape: Shape {
    let roofFraction: CGFloat

    func path(in rect: CGRect) -> Path {
        let roof: CGFloat = rect.height * min(0.6, max(0, roofFraction))
        let eave: CGFloat = rect.minY + roof
        let r: CGFloat = min(8, rect.width / 4, (rect.height - roof) / 4)
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: eave))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
        path.addQuadCurve(to: CGPoint(x: rect.maxX - r, y: rect.maxY), control: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
        path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY - r), control: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: eave))
        path.closeSubpath()
        return path
    }
}

/// One plot of the home street. Everything is placed from the plot's left edge (x)
/// and the street ground line (y = 0), exactly as street.js draws it; the frame reaches
/// `StreetPlotView.above` points above the ground and `below` points under it.
struct StreetPlotView: View {
    let id: Int
    let tile: CGFloat
    let currentLevel: Int
    let stars: Int
    let skin: String

    static func above(tile: CGFloat) -> CGFloat { return tile * 5 }
    static let below: CGFloat = 44

    private var house: StreetHouse { return RowhouseStreet.houseOf(id) }
    private var width: CGFloat { return CGFloat(RowhouseStreet.plotWidth(id, tile: Double(tile))) }
    private var up: CGFloat { return StreetPlotView.above(tile: tile) }
    private var isDone: Bool { return id < currentLevel }
    private var isCurrent: Bool { return id == currentLevel }
    private var hasMayor: Bool { return id == currentLevel + 1 }

    private static let silhouette: Color = streetRGB(74, 52, 120, 0.93)

    var body: some View {
        let h: StreetHouse = house
        let w: CGFloat = width
        ZStack(alignment: .topLeading) {
            joints(width: w)
            if RowhouseStreet.startsNewStreet(plot: id) {
                place(Rectangle().fill(streetRGB(90, 58, 90)), x: -5, y: -96, w: 5, h: 96)
            }
            if let mark = h.landmark {
                landmark(mark, width: w)
            } else if isDone {
                builtHouse(h)
            } else if !isCurrent {
                silhouetteHouse(h)
            }
            if isCurrent { buildingSite(width: w) }
            if RowhouseStreet.hasLamp(plot: id, house: h, current: currentLevel) { lamp() }
            plate(width: w)
            if isDone { starRow(width: w) }
            if hasMayor { mayor() }
        }
        .frame(width: w, height: up + StreetPlotView.below, alignment: .topLeading)
        .contentShape(Rectangle())
    }

    // MARK: - Placement

    /// Puts a view with its top-left corner at (x, y) where y is measured from the ground line.
    private func place<V: View>(_ view: V, x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat) -> some View {
        return view
            .frame(width: w, height: h)
            .offset(x: x, y: up + y)
    }

    private func sprite(_ name: String) -> some View {
        return Image(name).resizable().interpolation(.high)
    }

    // MARK: - Parts

    /// Paving joints every 28 pt (the paving band itself is static, behind the scroll view).
    private func joints(width w: CGFloat) -> some View {
        let count: Int = max(1, Int((w / 28).rounded(.up)))
        let colour: Color = streetRGB(110, 60, 90, 0.28)
        return ZStack(alignment: .topLeading) {
            ForEach(0..<count, id: \.self) { j in
                Rectangle().fill(colour)
                    .frame(width: 1.2, height: 25)
                    .offset(x: CGFloat(j) * 28, y: up)
            }
        }
    }

    private func builtHouse(_ h: StreetHouse) -> some View {
        let s: CGFloat = tile
        let glow = RowhouseStreet.glowRGB(skin: skin)
        let glowColour: Color = streetRGB(glow.r, glow.g, glow.b)
        let gradient = Gradient(stops: [
            .init(color: glowColour, location: 0),
            .init(color: glowColour.opacity(0.38), location: 0.35),
            .init(color: glowColour.opacity(0), location: 1)
        ])
        let storeys: [Int] = Array(0..<h.storeys)
        return ZStack(alignment: .topLeading) {
            // Glow first, so it reads as a warm halo around the lit storeys.
            ForEach(storeys, id: \.self) { k in
                if RowhouseStreet.isLit(plot: id, storey: k) {
                    place(Circle().fill(RadialGradient(gradient: gradient, center: .center, startRadius: 0, endRadius: s * 0.72)).opacity(0.32),
                          x: -s * 0.22, y: -CGFloat(k + 1) * s - s * 0.2, w: s * 1.44, h: s * 1.44)
                }
            }
            ForEach(storeys, id: \.self) { k in
                let kind: String = RowhouseStreet.storeyKind(k, of: h.storeys)
                let lit: Bool = RowhouseStreet.isLit(plot: id, storey: k)
                place(sprite(RowhouseStreet.tileName(colour: h.colour, kind: kind, lit: lit, skin: skin)),
                      x: 0, y: -CGFloat(k + 1) * s, w: s, h: s)
            }
            if let resident = RowhouseStreet.residentInWindow(plot: id, house: h) {
                residentWindow(resident)
            }
            if let cat = RowhouseStreet.catOnRoof(plot: id, house: h) {
                place(sprite(cat), x: s * 0.3, y: -CGFloat(h.storeys) * s - s * 0.28, w: s * 0.42, h: s * 0.42)
            }
        }
    }

    private func residentWindow(_ name: String) -> some View {
        let s: CGFloat = tile
        let ry: CGFloat = -s - s * 0.13
        return ZStack(alignment: .topLeading) {
            ZStack(alignment: .topLeading) {
                sprite(name)
                    .frame(width: s * 0.66, height: s * 0.66)
                    .offset(x: s * 0.09, y: s * 0.07)
            }
            .frame(width: s * 0.8, height: s * 0.62, alignment: .topLeading)
            .clipped()
            .offset(x: s * 0.1, y: up + ry - s * 0.75)
            place(RoundedRectangle(cornerRadius: 3).fill(streetRGB(138, 90, 62)),
                  x: s * 0.16, y: ry - s * 0.15, w: s * 0.68, h: s * 0.09)
            place(Rectangle().fill(streetRGB(255, 240, 220, 0.5)),
                  x: s * 0.18, y: ry - s * 0.145, w: s * 0.64, h: 1.3)
        }
    }

    private func silhouetteHouse(_ h: StreetHouse) -> some View {
        let s: CGFloat = tile
        let storeys: [Int] = Array(0..<h.storeys)
        return ZStack(alignment: .topLeading) {
            ForEach(storeys, id: \.self) { k in
                let name: String = "h\(h.colour)\(RowhouseStreet.storeyKind(k, of: h.storeys))0"
                place(silhouetteImage(name), x: 0, y: -CGFloat(k + 1) * s, w: s, h: s)
            }
        }
    }

    /// The image with a 93% purple wash on its own pixels (canvas source-atop in street.js).
    private func silhouetteImage(_ name: String) -> some View {
        return ZStack {
            sprite(name)
            Image(name).resizable().renderingMode(.template)
                .foregroundStyle(StreetPlotView.silhouette)
        }
    }

    private func landmark(_ mark: String, width w: CGFloat) -> some View {
        let mw: CGFloat = w * 1.62
        let mh: CGFloat = mw                       // mark_* sprites are square
        let gy: CGFloat = mh * 0.068               // sits a touch into the pavement
        let mid: CGFloat = w / 2
        let name: String = "mark_" + mark
        return ZStack(alignment: .topLeading) {
            if isDone {
                place(Circle().fill(RadialGradient(colors: [streetRGB(255, 190, 90, 0.28), streetRGB(255, 190, 90, 0)],
                                                   center: .center, startRadius: 0, endRadius: mh * 0.5)),
                      x: mid - mh * 0.5, y: gy - mh * 0.4 - mh * 0.5, w: mh, h: mh)
                place(sprite(name), x: mid - mw / 2, y: gy - mh, w: mw, h: mh)
            } else if !isCurrent {
                place(silhouetteImage(name), x: mid - mw / 2, y: gy - mh, w: mw, h: mh)
            }
        }
    }

    private func buildingSite(width w: CGFloat) -> some View {
        let s: CGFloat = tile
        let shape = StreetPlotOutlineShape(roofFraction: 0.26)
        return ZStack(alignment: .topLeading) {
            place(shape.fill(streetRGB(255, 226, 160, 0.16))
                    .overlay(shape.stroke(streetRGB(255, 240, 200, 0.95),
                                          style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round, dash: [6, 5]))),
                  x: 3, y: -s * 2.3, w: w - 6, h: s * 2.3)
            place(sprite("crane"), x: w / 2 - s * 0.8, y: -s * 1.44, w: s * 1.5, h: s * 1.5)
        }
    }

    private func lamp() -> some View {
        return ZStack(alignment: .topLeading) {
            place(Circle().fill(RadialGradient(colors: [streetRGB(255, 190, 90, 0.5), streetRGB(255, 190, 90, 0)],
                                               center: .center, startRadius: 0, endRadius: 34)),
                  x: -34, y: -34 - 34, w: 68, h: 68)
            place(sprite("lamp_cell"), x: -23, y: -40, w: 46, h: 46)
        }
    }

    /// street.js `plate`: the plot number under the house.
    private func plate(width w: CGFloat) -> some View {
        let hot: Bool = isCurrent
        let on: Bool = isDone
        let fill: Color = hot ? streetRGB(198, 47, 69) : (on ? streetRGB(36, 64, 127) : streetRGB(87, 72, 127))
        let line: Color = (on || hot) ? streetRGB(255, 246, 230) : streetRGB(181, 166, 208)
        let ink: Color = (on || hot) ? Color.white : streetRGB(222, 211, 242)
        return HStack(spacing: 0) {
            Spacer(minLength: 0)
            Text(String(id))
                .font(RH.font(12, .heavy))
                .foregroundStyle(ink)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 6.5)
                .frame(minWidth: 26, minHeight: 18, maxHeight: 18)
                .background(
                    ZStack {
                        RoundedRectangle(cornerRadius: 6).fill(streetRGB(30, 14, 54, 0.4)).offset(y: 2)
                        RoundedRectangle(cornerRadius: 6).fill(fill)
                        RoundedRectangle(cornerRadius: 4.5).stroke(line, lineWidth: 1.4).padding(2)
                    }
                )
            Spacer(minLength: 0)
        }
        .frame(width: w, height: 20)
        .offset(y: up + 4)
    }

    private func starRow(width w: CGFloat) -> some View {
        let won: Color = streetRGB(255, 194, 62)
        let empty: Color = streetRGB(70, 40, 90, 0.45)
        let edge: Color = streetRGB(154, 90, 16)
        return HStack(spacing: 0) {
            ForEach(0..<3, id: \.self) { q in
                ZStack {
                    StreetStarShape().fill(q < stars ? won : empty)
                    if q < stars { StreetStarShape().stroke(edge, lineWidth: 0.8) }
                }
                .frame(width: 10, height: 10)
            }
        }
        .frame(width: w, height: 10)
        .offset(y: up + 25.5)
    }

    /// Mayor Mittens waits on the plot after the building site.
    private func mayor() -> some View {
        return ZStack(alignment: .topLeading) {
            place(Ellipse().fill(streetRGB(40, 18, 60, 0.3)), x: 40 - 30, y: 17 - 6, w: 60, h: 12)
            place(sprite("mittens_wave"), x: 40 - 42, y: 20 - 84 * 0.97, w: 84, h: 84)
        }
    }
}
