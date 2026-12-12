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
                RoundedRectangle(cornerRadius: 3).fill(accent.opacity(0.22))
                    .overlay(RoundedRectangle(cornerRadius: 3).stroke(accent, lineWidth: 1.5))
                    .frame(width: max(frame.width, 2), height: max(frame.height, 2))
                    .rotationEffect(.degrees(area.rotation))
                    .offset(x: frame.minX, y: frame.minY)
            }
        }
    }

    private func tile(_ frame: CGRect, label: String?) -> some View {
        RoundedRectangle(cornerRadius: 4).fill(Palette.raised)
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(Palette.hairline, lineWidth: 1))
            .overlay(Text(label ?? "").font(.system(size: 9)).foregroundStyle(.secondary))
            .frame(width: max(frame.width, 2), height: max(frame.height, 2))
            .offset(x: frame.minX, y: frame.minY)
    }
}

/// A labelled number with its unit, as a form row.
struct NumberField: View {
    let label: String
    let suffix: String
    @Binding var value: Double
    var body: some View {
        LabeledContent(label) {
            HStack(spacing: 6) {
                TextField(label, value: $value, format: .number.precision(.fractionLength(0...2)))
                    .textFieldStyle(.roundedBorder).multilineTextAlignment(.trailing).frame(width: 90).labelsHidden()
                Text(suffix).foregroundStyle(.secondary).fixedSize().frame(minWidth: 26, alignment: .leading)
            }
        }
    }
}

/// What every driver section shows until the driver has been read.
struct DriverGate<Content: View>: View {
    @ObservedObject var store: OTDStore
    @ViewBuilder var content: (OTDDocument) -> Content
    var body: some View {
        if let document = store.document {
            content(document)
        } else {
            switch store.status {
            case .unavailable(let reason):
                StatusPlaceholder(icon: "exclamationmark.triangle", title: "O driver não respondeu", detail: reason) {
                    HStack {
                        Button("Tentar de novo") { store.load() }
                        Button("Reiniciar o driver") { store.restartDriver() }.disabled(store.busy)
                    }
                }
            default:
                StatusPlaceholder(icon: nil, title: "Lendo o driver…", detail: "") { EmptyView() }
            }
        }
    }
}

struct StatusPlaceholder<Actions: View>: View {
    let icon: String?
    let title: String
    let detail: String
    @ViewBuilder var actions: () -> Actions
    var body: some View {
        VStack(spacing: 12) {
            if let icon { Image(systemName: icon).font(.system(size: 40, weight: .light)).foregroundStyle(.secondary) }
            else { ProgressView() }
            Text(title).font(.title3.weight(.semibold))
            if !detail.isEmpty {
                Text(detail).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 420)
            }
            actions()
        }.frame(maxWidth: .infinity, maxHeight: .infinity).padding(40)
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
        DriverGate(store: store) { document in form(document) }
    }

    func form(_ document: OTDDocument) -> some View {
        let tablet = store.tabletSize
        return Form {
            Section {
                Picker("Modo", selection: Binding(
                    get: { document.isAbsolute },
                    set: { absolute in
                        store.edit { $0.setOutputMode(absolute ? "OpenTabletDriver.Desktop.Output.AbsoluteMode"
                                                               : "OpenTabletDriver.Desktop.Output.RelativeMode") }
                    })) {
                    Text("Absoluto").tag(true)
                    Text("Relativo").tag(false)
                }.pickerStyle(.segmented)
            } footer: {
                Text(document.isAbsolute ? "A caneta aponta um lugar da tela, como numa mesa com tela."
                                         : "A caneta empurra o cursor, como um mouse. O mapeamento de área não se aplica.")
            }

            if document.isAbsolute {
                Section {
                    AreaMap(bounds: CGRect(x: 0, y: 0, width: tablet?.width ?? document.tabletArea.width,
                                           height: tablet?.height ?? document.tabletArea.height),
                            area: document.tabletArea)
                        .frame(height: 150).padding(.vertical, 6)
                    NumberField(label: "Largura", suffix: "mm", value: areaBinding("Tablet", \.width))
                    NumberField(label: "Altura", suffix: "mm", value: areaBinding("Tablet", \.height))
                    NumberField(label: "Centro X", suffix: "mm", value: areaBinding("Tablet", \.x))
                    NumberField(label: "Centro Y", suffix: "mm", value: areaBinding("Tablet", \.y))
                    NumberField(label: "Rotação", suffix: "°", value: areaBinding("Tablet", \.rotation))
                    if let tablet {
                        Button("Usar a mesa inteira") {
                            store.edit { $0.setTabletArea(.covering(width: tablet.width, height: tablet.height)) }
                        }
                    }
                } header: { Text("Área da mesa") } footer: {
                    Text("A parte da superfície que responde. Reduzir aumenta a precisão e diminui o alcance.")
                }

                Section {
                    AreaMap(bounds: desktop.isNull ? CGRect(x: 0, y: 0, width: 1, height: 1) : desktop,
                            area: document.displayArea,
                            backdrop: store.screens.map { ($0.name, CGRect(x: $0.area.left, y: $0.area.top,
                                                                           width: $0.area.width, height: $0.area.height)) })
                        .frame(height: 150).padding(.vertical, 6)
                    NumberField(label: "Largura", suffix: "px", value: areaBinding("Display", \.width))
                    NumberField(label: "Altura", suffix: "px", value: areaBinding("Display", \.height))
                    NumberField(label: "Centro X", suffix: "px", value: areaBinding("Display", \.x))
                    NumberField(label: "Centro Y", suffix: "px", value: areaBinding("Display", \.y))
                    if !store.screens.isEmpty {
                        Menu("Usar uma tela inteira") {
                            ForEach(store.screens, id: \.index) { screen in
                                Button("\(screen.name) (\(Int(screen.area.width)) × \(Int(screen.area.height)))") {
                                    store.edit { $0.setDisplayArea(screen.area) }
                                }
                            }
                        }.fixedSize()
                    }
                } header: { Text("Área da tela") } footer: {
                    Text("Para onde essa parte da mesa aponta. Depois de reorganizar os monitores, confira se continua certa.")
                }

                Section("Bordas") {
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
        }.sectionForm()
    }

    func toggle(_ title: String, _ value: Bool, _ set: @escaping (Bool) -> Void) -> some View {
        Toggle(title, isOn: Binding(get: { value }, set: set))
    }
}

struct OTDPenView: View {
    @ObservedObject var store: OTDStore
    @State private var sample = PenSample()
    @State private var part = "TipButton"
    @State private var newPen = ""
    @State private var naming = false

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
        default: return "Botão \((Int(key.split(separator: ".").last ?? "0") ?? 0) + 1)"
        }
    }

    private static let parts = ["TipButton", "PenButtons.0", "PenButtons.1", "EraserButton"]

    var body: some View {
        DriverGate(store: store) { document in form(document) }
    }

    func form(_ document: OTDDocument) -> some View {
        Form {
            models

            Section {
                HStack(alignment: .top, spacing: 20) {
                    CurveEditor(points: curve, live: sample.pressure).frame(width: 260, height: 200)
                    VStack(alignment: .leading, spacing: 14) {
                        PenSketchPad(sample: $sample)
                            .frame(height: 118)
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).stroke(Palette.hairline, lineWidth: 1))
                            .overlay(alignment: .topLeading) {
                                Text("Risque aqui para testar").font(.caption).foregroundStyle(.secondary).padding(8)
                            }
                        HStack(spacing: 14) {
                            PressureGauge(pressure: sample.pressure)
                            Text(sample.inProximity
                                 ? String(format: "Inclinação\nx %.2f · y %.2f", sample.tilt.x, sample.tilt.y)
                                 : "Caneta fora de alcance")
                                .font(.caption).monospacedDigit().foregroundStyle(.secondary)
                        }
                    }.frame(maxWidth: .infinity)
                }.padding(.vertical, 6)
                if pluginInstalled {
                    Toggle("Aplicar a curva no driver", isOn: Binding(
                        get: { curveEnabled },
                        set: { on in store.edit { document in
                            document.ensureFilter(path: Self.curveFilter,
                                                  defaults: [Self.curveProperty: PressureCurve.json(PressureCurve.identity)])
                            document.setFilterEnabled(on, path: Self.curveFilter)
                        } }))
                }
                Button("Voltar para a reta") { curve.wrappedValue = PressureCurve.identity }
            } header: { Text("Curva de pressão") } footer: {
                Text(pluginInstalled
                     ? "Arraste os pontos; clique na grade para somar um, dois cliques nele para tirar. O risco de teste mostra a pressão crua; a curva só vale no driver depois de salvar."
                     : "O filtro da curva não está instalado. Rode sh PressureCurve/build.sh e reinicie o driver.")
                    .foregroundStyle(pluginInstalled ? Color.secondary : Color.orange)
            }

            Section {
                HStack(alignment: .center, spacing: 24) {
                    Group {
                        if let artwork = PenArtwork.named(store.activePen?.artwork) {
                            PenArtworkView(artwork: artwork, selected: $part)
                        } else {
                            PenDiagram(selected: $part, names: ["Botão 1", "Botão 2"])
                        }
                    }.frame(width: 90, height: 260)
                    Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 12) {
                        ForEach(Self.parts, id: \.self) { key in
                            GridRow {
                                Text(title(key)).fontWeight(part == key ? .semibold : .regular)
                                    .foregroundStyle(part == key ? accent : Palette.ink)
                                Picker(title(key), selection: Binding(get: { bindingPath(for: key) ?? "" },
                                                                      set: { part = key; setBinding($0.isEmpty ? nil : $0, for: key) })) {
                                    Text("Nada").tag("")
                                    ForEach(store.bindingTypes, id: \.path) { Text($0.name).tag($0.path) }
                                }.labelsHidden().frame(maxWidth: 240)
                            }
                            .contentShape(Rectangle())
                            .onHover { if $0 { part = key } }
                        }
                    }
                }.padding(.vertical, 6)
            } header: { Text("Ponta e botões") }

            Section("Sensores") {
                Toggle("Pressão", isOn: Binding(get: { !document.disablePressure },
                    set: { on in store.edit { $0.setBindingFlag(!on, key: "DisablePressure") } }))
                Toggle("Inclinação", isOn: Binding(get: { !document.disableTilt },
                    set: { on in store.edit { $0.setBindingFlag(!on, key: "DisableTilt") } }))
                LabeledContent("Limiar da ponta") {
                    HStack {
                        Slider(value: Binding(get: { document.tipThreshold },
                                              set: { value in store.edit { $0.setTipThreshold(value.rounded()) } }),
                               in: 0...100, step: 1).frame(width: 200)
                        Text("\(Int(document.tipThreshold))%").monospacedDigit().foregroundStyle(.secondary).frame(width: 40, alignment: .trailing)
                    }
                }
            }
        }.sectionForm()
    }

    // The XP-Pen panel picked a pen model to set the curve for; this does the same,
    // holding only pen settings so switching cannot disturb the area or calibration.
    var models: some View {
        Section {
            Picker("Modelo", selection: Binding(get: { store.pens.active ?? "" },
                                                set: { if !$0.isEmpty { store.usePen($0) } })) {
                if store.pens.active == nil { Text("Nenhum").tag("") }
                ForEach(store.pens.profiles) { Text($0.name).tag($0.name) }
            }
            if let active = store.pens.active {
                Picker("Desenho", selection: Binding(
                    get: { store.activePen?.artwork ?? "" },
                    set: { store.setArtwork($0.isEmpty ? nil : $0, for: active) })) {
                    Text("Genérico").tag("")
                    ForEach(PenArtwork.catalogue) { Text($0.name).tag($0.id) }
                }
            }
            HStack {
                if naming {
                    TextField("Nome do novo modelo", text: $newPen).textFieldStyle(.roundedBorder).labelsHidden().frame(maxWidth: 220)
                        .onSubmit(create)
                    Button("Criar", action: create).disabled(newPen.trimmingCharacters(in: .whitespaces).isEmpty)
                    Button("Cancelar") { naming = false; newPen = "" }
                } else {
                    Button("Novo modelo…") { naming = true }
                    if let active = store.pens.active {
                        Button("Guardar ajustes em \(active)") { store.updatePen(active) }
                            .help("Grava a curva, os sensores e os botões atuais neste modelo")
                        Spacer()
                        Button("Remover", role: .destructive) { store.removePen(active) }
                    }
                }
            }
        } header: { Text("Modelo da caneta") } footer: {
            Text(store.pens.profiles.isEmpty
                 ? "Um modelo guarda a curva, o limiar, os sensores e os botões — nunca a área nem a calibragem."
                 : "Trocar de modelo carrega os ajustes dele; salve para aplicar. Para alternar por um botão do controle, use a ação Comando avançado com: \(cycleCommand)")
            .textSelection(.enabled)
        }
    }

    private func create() {
        guard !newPen.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        store.capturePen(named: newPen); newPen = ""; naming = false
    }

    private var cycleCommand: String {
        "\(Bundle.main.executablePath ?? "OpenXPPen") --pen next"
    }
}

struct OTDFiltersView: View {
    @ObservedObject var store: OTDStore

    var body: some View {
        DriverGate(store: store) { document in form(document) }
    }

    func form(_ document: OTDDocument) -> some View {
        let filters = document.filters
        return Form {
            Section {
                ForEach(filters) { filter in
                    Toggle(isOn: Binding(get: { filter.enabled },
                                         set: { on in store.edit { $0.setFilterEnabled(on, path: filter.path) } })) {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(store.name(ofFilter: filter.path))
                                if filter.isCalibration {
                                    Text("calibragem").font(.caption2.weight(.medium))
                                        .padding(.horizontal, 6).padding(.vertical, 1)
                                        .background(Capsule().fill(Color.orange.opacity(0.18)))
                                        .foregroundStyle(.orange)
                                }
                            }
                            Text(filter.path).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            } header: { Text("Filtros instalados") } footer: {
                Text("Corrigem o sinal da caneta antes dele virar cursor, na ordem da lista. Desligar um vale na hora de salvar; os dados guardados nele não se perdem. Instalar e remover continua no OpenTabletDriver.")
            }
            if filters.contains(where: { $0.isCalibration && $0.enabled }) {
                Section {
                    Label("Este app nunca reescreve os pontos guardados na calibragem, e recusa qualquer gravação que os perderia. Medições e versões ficam em Calibração.",
                          systemImage: "checkmark.shield").foregroundStyle(.secondary)
                }
            }
        }.sectionForm()
    }
}
