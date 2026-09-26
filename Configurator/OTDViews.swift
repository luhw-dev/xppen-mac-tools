import SwiftUI

// A proportional plan of one space — the tablet surface, or the desktop — with
// the mapped area drawn on top of it.
struct AreaMap: View {
    let bounds: CGRect
    let area: OTDArea
    var backdrop: [(name: String, rect: CGRect)] = []

    // Result builders will not take a local function, so the scaling lives here.
    private func place(_ rect: CGRect, in size: CGSize) -> CGRect {
        let scale = min(size.width / max(bounds.width, 1), size.height / max(bounds.height, 1))
        let originX = (size.width - bounds.width * scale) / 2
        let originY = (size.height - bounds.height * scale) / 2
        return CGRect(x: originX + (rect.minX - bounds.minX) * scale,
                      y: originY + (rect.minY - bounds.minY) * scale,
                      width: rect.width * scale, height: rect.height * scale)
    }

    private var selection: CGRect { CGRect(x: area.left, y: area.top, width: area.width, height: area.height) }

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .topLeading) {
                if backdrop.isEmpty {
                    tile(place(bounds, in: geometry.size), label: nil)
                } else {
                    ForEach(Array(backdrop.enumerated()), id: \.offset) { _, screen in
                        tile(place(screen.rect, in: geometry.size), label: screen.name)
                    }
                }
                let frame = place(selection, in: geometry.size)
                RoundedRectangle(cornerRadius: 3).fill(accent.opacity(0.28))
                    .overlay(RoundedRectangle(cornerRadius: 3).stroke(accent, lineWidth: 1.5))
                    .frame(width: max(frame.width, 2), height: max(frame.height, 2))
                    .rotationEffect(.degrees(area.rotation))
                    .offset(x: frame.minX, y: frame.minY)
            }
        }
    }

    private func tile(_ frame: CGRect, label: String?) -> some View {
        RoundedRectangle(cornerRadius: 4).fill(Color(white: 0.16))
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color(white: 0.28), lineWidth: 1))
            .overlay(Text(label ?? "").font(.system(size: 9)).foregroundStyle(.secondary))
            .frame(width: max(frame.width, 2), height: max(frame.height, 2))
            .offset(x: frame.minX, y: frame.minY)
    }
}

struct NumberField: View {
    let label: String
    let suffix: String
    @Binding var value: Double
    var body: some View {
        HStack(spacing: 6) {
            Text(label).font(.caption).foregroundStyle(.secondary).frame(width: 46, alignment: .leading)
            TextField(label, value: $value, format: .number.precision(.fractionLength(0...2)))
                .textFieldStyle(.roundedBorder).frame(width: 78).labelsHidden()
            Text(suffix).font(.caption).foregroundStyle(.secondary)
        }
    }
}

struct OTDAreaView: View {
    @ObservedObject var store: OTDStore

    func areaBinding(_ path: String, _ component: WritableKeyPath<OTDArea, Double>) -> Binding<Double> {
        Binding(get: { (path == "Display" ? store.document?.displayArea : store.document?.tabletArea)?[keyPath: component] ?? 0 },
                set: { new in store.edit { document in
                    var area = path == "Display" ? document.displayArea : document.tabletArea
                    area[keyPath: component] = new
                    document.setArea(area, key: path)
                } })
    }

    var desktop: CGRect {
        store.screens.reduce(CGRect.null) { $0.union(CGRect(x: $1.area.left, y: $1.area.top,
                                                            width: $1.area.width, height: $1.area.height)) }
    }

    var body: some View {
        guard let document = store.document else { return AnyView(EmptyView()) }
        let tablet = store.tabletSize
        return AnyView(ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                Picker("Modo", selection: Binding(
                    get: { document.isAbsolute },
                    set: { absolute in
                        store.edit { editing in
                            editing.setOutputMode(absolute ? "OpenTabletDriver.Desktop.Output.AbsoluteMode"
                                                           : "OpenTabletDriver.Desktop.Output.RelativeMode")
                        }
                    })) {
                    Text("Absoluto — a caneta aponta um lugar da tela").tag(true)
                    Text("Relativo — a caneta empurra o cursor").tag(false)
                }.pickerStyle(.radioGroup)

                if document.isAbsolute {
                    section("Área da mesa", note: "A parte da superfície que responde. Reduzir aumenta a precisão e diminui o alcance.") {
                        HStack(alignment: .top, spacing: 22) {
                            AreaMap(bounds: CGRect(x: 0, y: 0, width: tablet?.width ?? document.tabletArea.width,
                                                   height: tablet?.height ?? document.tabletArea.height),
                                    area: document.tabletArea)
                                .frame(width: 300, height: 175)
                            VStack(alignment: .leading, spacing: 8) {
                                NumberField(label: "Largura", suffix: "mm", value: areaBinding("Tablet", \.width))
                                NumberField(label: "Altura", suffix: "mm", value: areaBinding("Tablet", \.height))
                                NumberField(label: "Centro X", suffix: "mm", value: areaBinding("Tablet", \.x))
                                NumberField(label: "Centro Y", suffix: "mm", value: areaBinding("Tablet", \.y))
                                NumberField(label: "Rotação", suffix: "°", value: areaBinding("Tablet", \.rotation))
                                if let tablet {
                                    Button("Usar a mesa inteira") {
                                        store.edit { $0.setTabletArea(.covering(width: tablet.width, height: tablet.height)) }
                                    }.buttonStyle(.bordered).padding(.top, 4)
                                }
                            }
                        }
                    }

                    section("Área da tela", note: "Para onde essa parte da mesa aponta.") {
                        HStack(alignment: .top, spacing: 22) {
                            AreaMap(bounds: desktop.isNull ? CGRect(x: 0, y: 0, width: 1, height: 1) : desktop,
                                    area: document.displayArea,
                                    backdrop: store.screens.map { ($0.name, CGRect(x: $0.area.left, y: $0.area.top,
                                                                                   width: $0.area.width, height: $0.area.height)) })
                                .frame(width: 300, height: 175)
                            VStack(alignment: .leading, spacing: 8) {
                                NumberField(label: "Largura", suffix: "px", value: areaBinding("Display", \.width))
                                NumberField(label: "Altura", suffix: "px", value: areaBinding("Display", \.height))
                                NumberField(label: "Centro X", suffix: "px", value: areaBinding("Display", \.x))
                                NumberField(label: "Centro Y", suffix: "px", value: areaBinding("Display", \.y))
                                if !store.screens.isEmpty {
                                    Menu("Usar uma tela inteira") {
                                        ForEach(store.screens, id: \.index) { screen in
                                            Button("\(screen.name) (\(Int(screen.area.width))×\(Int(screen.area.height)))") {
                                                store.edit { $0.setDisplayArea(screen.area) }
                                            }
                                        }
                                    }.fixedSize().padding(.top, 4)
                                }
                            }
                        }
                    }

                    section("Comportamento nas bordas", note: nil) {
                        VStack(alignment: .leading, spacing: 10) {
                            toggle("Prender o cursor dentro da área", document.enableClipping) { on in
                                store.edit { $0.setFlag(on, key: "EnableClipping") }
                            }
                            toggle("Ignorar toques fora da área", document.enableAreaLimiting) { on in
                                store.edit { $0.setFlag(on, key: "EnableAreaLimiting") }
                            }
                            toggle("Travar a proporção entre mesa e tela", document.lockAspectRatio) { on in
                                store.edit { $0.setFlag(on, key: "LockAspectRatio") }
                            }
                        }
                    }
                } else {
                    Text("No modo relativo o mapeamento de área não se aplica.").foregroundStyle(.secondary)
                }
            }.padding(28).frame(maxWidth: .infinity, alignment: .leading)
        })
    }

    func toggle(_ title: String, _ value: Bool, _ set: @escaping (Bool) -> Void) -> some View {
        Toggle(title, isOn: Binding(get: { value }, set: set)).toggleStyle(.switch).tint(accent)
    }

    @ViewBuilder func section<Content: View>(_ title: String, note: String?, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.headline)
            if let note { Text(note).font(.callout).foregroundStyle(.secondary) }
            content()
        }
    }
}

struct OTDPenView: View {
    @ObservedObject var store: OTDStore
    @State private var sample = PenSample()
    @State private var part = "TipButton"
    @State private var newPen = ""

    static let curveFilter = "XPPenTools.PressureCurve"
    static let curveProperty = "Curve points JSON"

    private var pluginInstalled: Bool { store.filterNames[Self.curveFilter] != nil }
    private var curveEnabled: Bool {
        store.document?.filters.first { $0.path == Self.curveFilter }?.enabled ?? false
    }

    private var curve: Binding<[CGPoint]> {
        Binding(get: {
            guard let json = store.document?.filterSetting(Self.curveFilter, property: Self.curveProperty),
                  let parsed = PressureCurve.points(fromJSON: json) else { return PressureCurve.identity }
            return parsed
        }, set: { updated in
            guard (try? PressureCurve.validate(updated)) != nil else { return }
            store.edit { document in
                document.ensureFilter(path: Self.curveFilter,
                                      defaults: [Self.curveProperty: PressureCurve.json(PressureCurve.identity)])
                document.setFilterSetting(PressureCurve.json(updated), property: Self.curveProperty, path: Self.curveFilter)
            }
        })
    }

    private func bindingPath(for key: String) -> String? {
        guard let document = store.document else { return nil }
        if key == "TipButton" { return document.tipBinding }
        if key == "EraserButton" { return document.eraserBinding }
        let index = Int(key.split(separator: ".").last ?? "0") ?? 0
        return document.penButtons.indices.contains(index) ? document.penButtons[index] : nil
    }

    private func setBinding(_ path: String?, for key: String) {
        store.edit { document in
            if key.hasPrefix("PenButtons") {
                document.setBinding(path: path, at: "PenButtons", index: Int(key.split(separator: ".").last ?? "0") ?? 0)
            } else {
                document.setBinding(path: path, at: key)
            }
        }
    }

    private func title(_ key: String) -> String {
        switch key {
        case "TipButton": return "Ponta"
        case "EraserButton": return "Borracha"
        default: return "Botão \((Int(key.split(separator: ".").last ?? "0") ?? 0) + 1) da caneta"
        }
    }

    var body: some View {
        guard let document = store.document else { return AnyView(EmptyView()) }
        return AnyView(ScrollView {
            VStack(alignment: .leading, spacing: 0) {
            penModelBar
            HStack(alignment: .top, spacing: 26) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Curva de pressão").font(.headline)
                        Spacer()
                        Button("Reta") { curve.wrappedValue = PressureCurve.identity }
                            .buttonStyle(.bordered).controlSize(.small)
                    }
                    CurveEditor(points: curve, live: sample.pressure).frame(width: 300, height: 240)
                    Text(pluginInstalled
                         ? "Arraste os pontos. Clique na grade para somar um ponto, dois cliques nele para tirar."
                         : "O filtro de curva ainda não está instalado. Rode `sh PressureCurve/build.sh` e reinicie o driver.")
                        .font(.caption).foregroundStyle(pluginInstalled ? Color.secondary : Color.orange)
                        .fixedSize(horizontal: false, vertical: true).frame(width: 300, alignment: .leading)
                    if pluginInstalled {
                        Toggle("Aplicar a curva no driver", isOn: Binding(
                            get: { curveEnabled },
                            set: { on in store.edit { document in
                                document.ensureFilter(path: Self.curveFilter,
                                                      defaults: [Self.curveProperty: PressureCurve.json(PressureCurve.identity)])
                                document.setFilterEnabled(on, path: Self.curveFilter)
                            } })).toggleStyle(.switch).tint(accent)
                    }

                    Text("Teste").font(.headline).padding(.top, 8)
                    PenSketchPad(sample: $sample)
                        .frame(width: 300, height: 150)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color(white: 0.25), lineWidth: 1))
                    Text("Risque aqui para ver a pressão. Este traço é só teste; a curva acima só vale depois de salvar.")
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true).frame(width: 300, alignment: .leading)
                }

                VStack(spacing: 10) {
                    if let artwork = PenArtwork.named(store.activePen?.artwork) {
                        PenArtworkView(artwork: artwork, selected: $part)
                            .frame(width: 110, height: 330)
                        Text(artwork.name).font(.caption).foregroundStyle(.secondary)
                    } else {
                        PenDiagram(selected: $part, names: ["Botão 1 da caneta", "Botão 2 da caneta"])
                            .frame(width: 90, height: 330)
                    }
                }.padding(.top, 20)

                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 10) {
                        Toggle("Pressão", isOn: Binding(get: { !document.disablePressure },
                            set: { on in store.edit { $0.setBindingFlag(!on, key: "DisablePressure") } }))
                        Toggle("Inclinação", isOn: Binding(get: { !document.disableTilt },
                            set: { on in store.edit { $0.setBindingFlag(!on, key: "DisableTilt") } }))
                    }.toggleStyle(.checkbox)

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Limiar da ponta").font(.headline)
                        HStack {
                            Slider(value: Binding(get: { document.tipThreshold },
                                                  set: { value in store.edit { $0.setTipThreshold(value.rounded()) } }),
                                   in: 0...100, step: 1).tint(accent).frame(width: 180)
                            Text("\(Int(document.tipThreshold))%").font(.system(size: 12, design: .monospaced)).foregroundStyle(accent)
                        }
                    }

                    Divider()

                    VStack(alignment: .leading, spacing: 8) {
                        Text(title(part)).font(.headline)
                        Picker(title(part), selection: Binding(get: { bindingPath(for: part) ?? "" },
                                                               set: { setBinding($0.isEmpty ? nil : $0, for: part) })) {
                            Text("Nada").tag("")
                            ForEach(store.bindingTypes, id: \.path) { Text($0.name).tag($0.path) }
                        }.labelsHidden().frame(width: 230)
                        Button("Borracha") { part = "EraserButton" }.buttonStyle(.link).font(.callout)
                        Text("Clique na caneta ao lado para escolher outra parte.").font(.caption).foregroundStyle(.secondary)
                    }

                    Divider()

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Pressão agora").font(.headline)
                        PressureGauge(pressure: sample.pressure)
                        Text(sample.inProximity
                             ? String(format: "inclinação  x %.2f   y %.2f", sample.tilt.x, sample.tilt.y)
                             : "caneta fora de alcance")
                            .font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary)
                    }
                }.frame(width: 260)
            }.padding(28)
            }
        })
    }

    // The XP-Pen panel picked a pen model to set the curve for; this does the same,
    // holding only pen settings so switching cannot disturb the area or calibration.
    var penModelBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "pencil.and.scribble").foregroundStyle(accent)
                Text("Modelo da caneta").font(.headline)
                Picker("Modelo", selection: Binding(get: { store.pens.active ?? "" },
                                                    set: { if !$0.isEmpty { store.usePen($0) } })) {
                    Text("—").tag("")
                    ForEach(store.pens.profiles) { Text($0.name).tag($0.name) }
                }.labelsHidden().frame(width: 200)
                if let active = store.pens.active {
                    Picker("Imagem", selection: Binding(
                        get: { store.activePen?.artwork ?? "" },
                        set: { store.setArtwork($0.isEmpty ? nil : $0, for: active) })) {
                        Text("Desenho").tag("")
                        ForEach(PenArtwork.catalogue) { Text($0.name).tag($0.id) }
                    }.labelsHidden().frame(width: 130).help("Qual caneta desenhar")
                    Button("Atualizar") { store.updatePen(active) }
                        .help("Grava os ajustes atuais neste modelo")
                    Button(role: .destructive) { store.removePen(active) } label: { Image(systemName: "trash") }
                        .help("Remover este modelo")
                }
                Divider().frame(height: 18)
                TextField("Nome do novo modelo", text: $newPen).textFieldStyle(.roundedBorder).frame(width: 160)
                Button("Criar") { store.capturePen(named: newPen); newPen = "" }
                    .disabled(newPen.trimmingCharacters(in: .whitespaces).isEmpty)
                Spacer()
            }
            Text(store.pens.profiles.isEmpty
                 ? "Cada modelo guarda a curva, o limiar da ponta, pressão, inclinação e os vínculos dos botões — nada de área nem de calibragem."
                 : "Trocar de modelo carrega os ajustes dele; salve para aplicar. Um botão do controle pode alternar: ação Comando avançado com `\(cycleCommand)`.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }.padding(.horizontal, 28).padding(.top, 22).padding(.bottom, 4)
    }

    private var cycleCommand: String {
        "\(Bundle.main.executablePath ?? "ACK05Configurator") --pen next"
    }
}

struct OTDFiltersView: View {
    @ObservedObject var store: OTDStore

    var body: some View {
        guard let document = store.document else { return AnyView(EmptyView()) }
        let filters = document.filters
        return AnyView(ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Filtros do OpenTabletDriver").font(.headline)
                Text("Plugins que corrigem o sinal da caneta antes dele virar cursor. Desligar um muda o resultado na hora; os dados guardados dentro dele não são apagados.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)

                if filters.contains(where: { $0.isCalibration && $0.enabled }) {
                    Label("A calibragem do seu painel está entre estes filtros. Este app nunca reescreve os pontos guardados nela, e recusa qualquer gravação que os perderia.",
                          systemImage: "checkmark.shield").font(.callout).foregroundStyle(accent)
                        .fixedSize(horizontal: false, vertical: true)
                }

                ForEach(filters) { filter in
                    HStack(alignment: .top, spacing: 14) {
                        Toggle("", isOn: Binding(get: { filter.enabled },
                                                 set: { on in store.edit { $0.setFilterEnabled(on, path: filter.path) } }))
                            .toggleStyle(.switch).tint(accent).labelsHidden()
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 8) {
                                Text(store.name(ofFilter: filter.path)).font(.system(size: 14, weight: .semibold))
                                if filter.isCalibration {
                                    Text("calibragem").font(.caption2).padding(.horizontal, 7).padding(.vertical, 2)
                                        .background(Capsule().fill(accent.opacity(0.22)))
                                        .overlay(Capsule().stroke(accent.opacity(0.6), lineWidth: 1)).foregroundStyle(accent)
                                }
                            }
                            Text(filter.path).font(.caption).foregroundStyle(.secondary)
                            if filter.settingsPayload > 0 {
                                Text("\(filter.settingsPayload) caracteres de dados guardados").font(.caption2).foregroundStyle(.secondary)
                            }
                        }
                        Spacer(minLength: 0)
                    }.padding(14)
                        .background(RoundedRectangle(cornerRadius: 9).fill(Color(white: 0.115)))
                        .overlay(RoundedRectangle(cornerRadius: 9).stroke(filter.isCalibration ? accent.opacity(0.4) : Color(white: 0.2), lineWidth: 1))
                }

                Text("Instalar e remover plugins continua no OpenTabletDriver. Aqui você só liga e desliga o que já está instalado.")
                    .font(.caption).foregroundStyle(.secondary)
            }.padding(28).frame(maxWidth: .infinity, alignment: .leading)
        })
    }
}
