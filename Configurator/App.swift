import SwiftUI
import AppKit

// The app's own teal, on a dark ground, with Liquid Glass where macOS has it.
let accent = Color(red:0.38,green:0.90,blue:0.75)
enum Palette {
    /// Raised surfaces drawn inside a form row: diagrams, curve, sketch pad.
    static let well = Color.white.opacity(0.045)
    static let raised = Color.white.opacity(0.09)
    static let hairline = Color.white.opacity(0.12)
    static let ink = Color.primary
    /// Text on the teal: it is light enough that white would wash out.
    static let onAccent = Color(red:0.02,green:0.10,blue:0.08)
}

extension View {
    /// Liquid Glass on macOS 26 and later; a translucent material before it.
    @ViewBuilder func glass<S: Shape>(_ tint: Color? = nil, interactive: Bool = false, in shape: S) -> some View {
        if #available(macOS 26.0, *) {
            glassEffect(Glass.regular.tint(tint).interactive(interactive), in: shape)
        } else {
            background(shape.fill(.ultraThinMaterial)).overlay(shape.fill(tint ?? .clear).allowsHitTesting(false))
        }
    }

    @ViewBuilder func glassButton(prominent: Bool = false) -> some View {
        if #available(macOS 26.0, *) {
            if prominent { buttonStyle(.glassProminent).foregroundStyle(Palette.onAccent) } else { buttonStyle(.glass) }
        } else {
            if prominent { buttonStyle(.borderedProminent).foregroundStyle(Palette.onAccent) } else { buttonStyle(.bordered) }
        }
    }
}

extension View {
    /// A grouped form over the ambient ground instead of its own flat fill.
    func sectionForm() -> some View { formStyle(.grouped).scrollContentBackground(.hidden) }
}

/// The ground every section floats on: deep, with a slow teal light for the glass to catch.
struct Ambient: View {
    var body: some View {
        ZStack {
            Color(red:0.035,green:0.045,blue:0.05)
            RadialGradient(colors:[accent.opacity(0.20), .clear], center:.topLeading, startRadius:0, endRadius:620)
            RadialGradient(colors:[Color(red:0.20,green:0.35,blue:0.85).opacity(0.14), .clear], center:.bottomTrailing, startRadius:0, endRadius:700)
        }.ignoresSafeArea()
    }
}

struct Recorder: NSViewRepresentable {
    var onKey: (String) -> Void
    func makeNSView(context:Context) -> CaptureView { let v = CaptureView(); v.onKey = onKey; DispatchQueue.main.async { v.window?.makeFirstResponder(v) }; return v }
    func updateNSView(_ v:CaptureView,context:Context) { v.onKey = onKey }
    class CaptureView: NSView {
        var onKey: ((String)->Void)?
        override var acceptsFirstResponder: Bool { true }
        override func performKeyEquivalent(with event:NSEvent) -> Bool { capture(event); return true }
        override func keyDown(with event:NSEvent) { capture(event) }
        func capture(_ e:NSEvent) {
            // Use the same ANSI key codes as the driver, including non-US layouts.
            let names = ["a","s","d","f","h","g","z","x","c","v","b","q","w","e","r","y","t","1","2","3","4","6","5","=","9","7","-","8","0","]","o","u","[","i","p","l","j","k","n","m","return","tab","space","delete","escape","left","right","down","up"]
            guard let key = names.first(where:{ KeyStroke($0)?.keyCode == e.keyCode }) else { NSSound.beep(); return }
            var parts:[String] = []
            if e.modifierFlags.contains(.control) { parts.append("ctrl") }; if e.modifierFlags.contains(.option) { parts.append("opt") }; if e.modifierFlags.contains(.shift) { parts.append("shift") }; if e.modifierFlags.contains(.command) { parts.append("cmd") }
            parts.append(key); onKey?(parts.joined(separator:"+"))
        }
    }
}

// The rows that edit one action. Laid out as form rows, so it sits inside a Section.
struct ActionEditor: View {
    @Binding var action: [String:Any]
    @State private var recording = false
    func field(_ key:String,_ fallback:String = "") -> Binding<String> { Binding(get:{action[key] as? String ?? fallback},set:{action[key] = $0}) }
    static let common = ["Desfazer|cmd+z","Refazer|shift+cmd+z","Pincel|b","Borracha|e","Mover tela|space","Salvar|cmd+s","Ocultar painéis|tab","Aumentar pincel|]","Diminuir pincel|[","Aumentar zoom|cmd+=","Diminuir zoom|cmd+-"]
    static let media = ["volume_up|Aumentar volume","volume_down|Diminuir volume","mute|Silenciar","brightness_up|Aumentar brilho","brightness_down|Diminuir brilho","play_pause|Reproduzir / pausar","next|Próxima faixa","previous|Faixa anterior"]

    var body: some View {
        Group {
            Picker("Ação",selection:Binding(get:{action["type"] as? String ?? "none"},set:{action["type"] = $0; recording = false; if $0 == "mediaKey",action["key"] == nil {action["key"] = "volume_up"}})) {
                Text("Atalho de teclado").tag("keystroke")
                Text("Alternar modos da rodinha").tag("wheelModeCycle")
                Text("Multimídia").tag("mediaKey")
                Text("Mostrar bateria").tag("battery")
                Divider()
                Text("Comando avançado").tag("shell")
                Text("Sem ação").tag("none")
            }
            switch action["type"] as? String {
            case "keystroke":
                LabeledContent("Atalho") {
                    HStack {
                        TextField("cmd+z",text:field("keystroke")).textFieldStyle(.roundedBorder).labelsHidden().frame(maxWidth:160).accessibilityLabel("Atalho de teclado")
                        Button(recording ? "Cancelar" : "Gravar…") { recording.toggle() }
                        Menu("Comuns") {
                            ForEach(Self.common,id:\.self) { option in
                                let pieces = option.split(separator:"|").map(String.init)
                                Button("\(pieces[0])  \(pieces[1])") { action["keystroke"] = pieces[1] }
                            }
                        }.fixedSize()
                    }
                }
                if recording {
                    Text("Pressione a combinação no teclado…").foregroundStyle(accent)
                        .background(Recorder { action["keystroke"] = $0; recording = false }.frame(width:1,height:1))
                }
            case "mediaKey":
                Picker("Tecla",selection:field("key","volume_up")) {
                    ForEach(Self.media,id:\.self) { s in let p=s.split(separator:"|").map(String.init); Text(p[1]).tag(p[0]) }
                }
            case "shell":
                LabeledContent("Comando") { TextField("comando",text:field("command")).textFieldStyle(.roundedBorder).labelsHidden() }
            default: EmptyView()
            }
        }.onDisappear { recording = false }
    }

    /// What the chosen action does, for the section footer.
    static func note(_ action:[String:Any]) -> String {
        switch action["type"] as? String {
        case "keystroke": return "Vai para o app em primeiro plano. Espaço fica pressionado enquanto você segura o botão; os outros atalhos, e a rodinha, enviam um toque. ⌘ cmd · ⇧ shift · ⌥ opt · ⌃ ctrl."
        case "wheelModeCycle": return "Cada clique passa para o próximo modo da rodinha, na ordem da lista de modos."
        case "shell": return "Executado ao pressionar. Salvar não executa o comando."
        case "battery": return "Precisa de um comando de sobreposição configurado no driver."
        case "mediaKey": return "Funciona em qualquer app."
        default: return "Este botão não envia nada."
        }
    }
}

enum WorkspaceSection: String, CaseIterable, Identifiable {
    case pen, area, calibration, filters, display, remote
    var id: String { rawValue }
    var title: String {
        switch self {
        case .pen: return "Caneta"; case .area: return "Área"; case .calibration: return "Calibração"
        case .filters: return "Filtros"; case .display: return "Tela"; case .remote: return "Controle"
        }
    }
    var icon: String {
        switch self {
        case .pen: return "pencil.tip"; case .area: return "rectangle.dashed"; case .calibration: return "scope"
        case .filters: return "line.3.horizontal.decrease"; case .display: return "sun.max.fill"; case .remote: return "dial.medium.fill"
        }
    }
    /// The tile behind the icon, as in System Settings.
    var tile: Color {
        switch self {
        case .pen: return .blue; case .area: return .indigo; case .calibration: return .orange
        case .filters: return .gray; case .display: return .teal; case .remote: return .purple
        }
    }
    // Everything the OpenTabletDriver owns shares one edit-and-save cycle.
    var usesDriver: Bool { self == .area || self == .pen || self == .filters }

    /// The sidebar, grouped by the device each section configures.
    static let groups: [(String, [WorkspaceSection])] = [
        ("Caneta · OpenTabletDriver", [.pen, .area, .calibration, .filters]),
        ("Artist Ultra 16", [.display]),
        ("Shortcut Remote ACK05", [.remote]),
    ]
}

struct SectionIcon: View {
    let section: WorkspaceSection
    var body: some View {
        Image(systemName: section.icon).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white)
            .frame(width: 20, height: 20)
            .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(section.tile.gradient))
    }
}

struct ContentView: View {
    @ObservedObject var store:Store
    @ObservedObject var display:DisplayStore
    @ObservedObject var otd:OTDStore
    @ObservedObject var calibration:CalibrationStore
    @State private var discard = false
    @AppStorage("section") private var section:WorkspaceSection = .pen

    var body: some View {
        NavigationSplitView {
            // Rows are plain buttons that set the section, with the highlight drawn
            // here: List's own selection binding did not reach the detail column.
            List {
                ForEach(WorkspaceSection.groups, id:\.0) { group in
                    Section(group.0) {
                        ForEach(group.1) { item in
                            Button { section = item } label: {
                                HStack(spacing:8) {
                                    SectionIcon(section:item)
                                    Text(item.title).fontWeight(item == section ? .semibold : .regular)
                                        .foregroundStyle(item == section ? Palette.onAccent : Palette.ink)
                                    Spacer(minLength:0)
                                    if hasUnsaved(item) {
                                        Circle().fill(item == section ? Palette.onAccent : Color.orange).frame(width:7,height:7)
                                            .help("Alterações não salvas")
                                    }
                                }.padding(.vertical,4).padding(.horizontal,8)
                                .background {
                                    if item == section {
                                        Color.clear.glass(accent.opacity(0.85), in: RoundedRectangle(cornerRadius:9,style:.continuous))
                                    }
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .listRowBackground(Color.clear)
                            .accessibilityAddTraits(item == section ? .isSelected : [])
                        }
                    }
                }
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min:200,ideal:220,max:260)
        } detail: {
            detail.navigationTitle(section.title).navigationSubtitle(status)
                .frame(maxWidth:.infinity,maxHeight:.infinity)
                .background(Ambient())
                .toolbar { toolbar }
        }
        .frame(minWidth:900,minHeight:620)
        .preferredColorScheme(.dark)
        .tint(accent)
        .onAppear { display.discover(); otd.load() }
        .alert("O driver recusou",isPresented:Binding(get:{otd.error != nil},set:{if !$0 {otd.error=nil}})) {Button("OK",role:.cancel) {otd.error=nil}} message:{Text(otd.error ?? "")}
        .alert("Não foi possível concluir",isPresented:Binding(get:{store.error != nil},set:{if !$0 {store.error=nil}})) {Button("OK",role:.cancel) {store.error=nil}} message:{Text(store.error ?? "")}
        .confirmationDialog("Descartar alterações e recarregar?",isPresented:$discard) {Button("Descartar alterações",role:.destructive){store.reload()}}
    }

    @ViewBuilder var detail: some View {
        switch section {
        case .pen: OTDPenView(store:otd)
        case .area: OTDAreaView(store:otd)
        case .calibration: CalibrationSectionView(store:calibration,otd:otd)
        case .filters: OTDFiltersView(store:otd)
        case .display: DisplayView(store:display)
        case .remote: RemoteSettingsView(store:store)
        }
    }

    /// Unsaved work shows beside the section that holds it.
    func hasUnsaved(_ item:WorkspaceSection) -> Bool {
        (item.usesDriver && otd.dirty) || (item == .remote && store.dirty)
    }

    /// One line under the title: what is applied, and what is not yet.
    var status: String {
        if section == .remote { return store.dirty ? "Alterações não salvas" : store.message }
        if section.usesDriver {
            if otd.windowOpen { return "A janela do OpenTabletDriver está aberta e sobrescreve tudo ao fechar" }
            return otd.dirty ? "Alterações não salvas no driver" : otd.message
        }
        if section == .calibration {
            return calibration.installed.map {"Instalada: versão \($0.number), de \($0.date)"} ?? "A calibragem instalada não está entre as versões guardadas"
        }
        return display.message
    }

    @ToolbarContentBuilder var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement:.primaryAction) {
            if section == .remote {
                Button("Recarregar") { if store.dirty {discard = true} else {store.reload()} }.glassButton()
                SaveButton(dirty:store.dirty) {store.save()}
            } else if section.usesDriver {
                if otd.busy { ProgressView().controlSize(.small) }
                Button {otd.restartDriver()} label:{Label("Reiniciar driver",systemImage:"arrow.triangle.2.circlepath")}.disabled(otd.busy || otd.dirty).help("Reinicia o driver da caneta (OpenTabletDriver) e o do toque (XTouchDriver)")
                Button("Descartar") {otd.discard()}.glassButton().disabled(!otd.dirty || otd.busy)
                SaveButton(dirty:otd.dirty && !otd.busy) {otd.save()}
            } else if section == .calibration {
                Button {calibration.load()} label:{Label("Reler versões",systemImage:"arrow.clockwise")}.disabled(calibration.busy)
            } else {
                Button {display.discover()} label:{Label("Reler painel",systemImage:"arrow.clockwise")}.disabled(display.busy)
            }
        }
    }
}

/// Blue only when there is something to save, so it never reads as pending when it is not.
struct SaveButton: View {
    let dirty: Bool
    let action: () -> Void
    var body: some View {
        if dirty {
            Button("Salvar", action: action).glassButton(prominent: true).keyboardShortcut("s", modifiers: .command)
        } else {
            Button("Salvar", action: action).glassButton().disabled(true)
        }
    }
}

struct RemoteSettingsView: View {
    @ObservedObject var store:Store
    @State private var selected = "BTN_1"
    @AppStorage("remoteRotation") private var rotation = 0
    func title(_ id:String)->String { id == "DIAL" ? "Clique central" : id == "WHEEL" ? "Rodinha" : "Botão K\(id.dropFirst(4))" }

    var body: some View {
        Form {
            Section {
                RemoteDiagram(selected:$selected,rotation:rotation,store:store)
                    .frame(maxWidth:.infinity).frame(height:rotation == 90 || rotation == 270 ? 400 : 300)
                Picker("Orientação do controle",selection:$rotation) {
                    Text("0°").tag(0);Text("90°").tag(90);Text("180°").tag(180);Text("270°").tag(270)
                }.pickerStyle(.segmented).help("Só gira o desenho, para ficar como o controle está na sua mesa")
            } footer: {
                Text("Clique numa tecla para configurar. O aro é a rodinha; o círculo do meio, o clique central.")
            }
            if selected == "WHEEL" { wheel } else {
                Section {
                    ActionEditor(action:Binding(get:{store.action(selected)},set:{store.setAction(selected,$0)})).id(selected)
                } header: {
                    Text(title(selected))
                } footer: { Text(ActionEditor.note(store.action(selected))) }
            }
        }.sectionForm()
    }

    @ViewBuilder var wheel: some View {
        ForEach(Array(store.modeIDs.enumerated()),id:\.element) { index, id in
            Section {
                TextField("Nome",text:Binding(get:{store.mode(id)["name"] as? String ?? ""},set:{store.updateMode(id,field:"name",value:$0)}))
                ForEach(["cw","ccw"],id:\.self) { direction in
                    Label(direction == "cw" ? "Girar no sentido horário" : "Girar no sentido anti-horário",
                          systemImage:direction == "cw" ? "arrow.clockwise" : "arrow.counterclockwise").font(.headline).padding(.top,4)
                    ActionEditor(action:Binding(get:{store.mode(id)[direction] as? [String:Any] ?? ["type":"none"]},set:{store.updateMode(id,field:direction,value:$0)}))
                }
            } header: {
                HStack {
                    Text("Modo \(index+1) da rodinha")
                    Spacer()
                    Button {store.moveModeUp(id)} label:{Image(systemName:"arrow.up")}.buttonStyle(.borderless)
                        .disabled(index == 0).help("Mover para cima")
                    Button(role:.destructive) {store.removeMode(id)} label:{Image(systemName:"trash")}.buttonStyle(.borderless)
                        .help("Remover este modo")
                }
            }
        }
        Section {
            Button("Adicionar modo",systemImage:"plus") {store.addMode()}
        } footer: {
            Text("A ação Alternar modos da rodinha percorre os modos nesta ordem.")
        }
    }
}

struct RemoteDiagram:View {
    @Binding var selected:String
    var rotation:Int
    @ObservedObject var store:Store
    @State private var hovered:String?
    let keys:[(Int,CGFloat,CGFloat,CGFloat,CGFloat)] = [
        (1,180,35,53,57),(2,240,35,53,57),(3,300,35,53,57),
        (4,180,99,53,57),(5,240,99,53,57),(6,300,99,53,57),
        (7,360,35,53,121),(8,180,163,53,55),(9,240,163,113,55),(10,360,163,53,55)
    ]
    var body:some View {
        ZStack(alignment:.topLeading) {
            // The remote itself: a slab of glass the keys sit in.
            Color.clear.frame(width:430,height:235)
                .glass(Color.white.opacity(0.03), in: RoundedRectangle(cornerRadius:26,style:.continuous))
                .offset(x:0,y:10)
            Button {selected="WHEEL"} label: {
                Circle().fill(Color.clear)
                    .glass(selected == "WHEEL" ? accent.opacity(0.35) : nil, interactive:true, in: Circle())
                    .overlay(Circle().stroke(selected == "WHEEL" || hovered == "WHEEL" ? accent : Palette.hairline,lineWidth:selected == "WHEEL" ? 2.5 : 1))
                    .overlay(Image(systemName:"arrow.trianglehead.2.clockwise.rotate.90").font(.system(size:62,weight:.ultraLight)).foregroundStyle(.white.opacity(selected == "WHEEL" ? 0.45 : 0.16)))
            }.buttonStyle(.plain).frame(width:137,height:137).position(x:87,y:74).accessibilityLabel("Rodinha").help("Configurar os modos da rodinha").onHover {hovered = $0 ? "WHEEL" : nil}
            Button {selected="DIAL"} label: {
                Circle().fill(Color.clear)
                    .glass(selected == "DIAL" ? accent.opacity(0.9) : Color.black.opacity(0.25), interactive:true, in: Circle())
            }.buttonStyle(.plain).frame(width:49,height:49).position(x:87,y:74).accessibilityLabel("Clique central").help("Clique central: " + actionTitle(store.action("DIAL")))
            ForEach(keys,id:\.0) { key in
                let id="BTN_\(key.0)"
                let chosen = selected == id
                Button {selected=id} label: {
                    VStack(spacing:5) {
                        Text("K\(key.0)").font(.system(size:13,weight:.semibold))
                        Text(actionTitle(store.action(id))).font(.system(size:9,weight:.medium)).lineLimit(1).minimumScaleFactor(0.7).opacity(0.72)
                    }.padding(.horizontal,4).frame(width:key.3,height:key.4)
                        .foregroundStyle(chosen ? Palette.onAccent : Color.white)
                        .glass(chosen ? accent.opacity(0.9) : (hovered == id ? Color.white.opacity(0.06) : nil),
                               interactive:true, in: RoundedRectangle(cornerRadius:10,style:.continuous))
                }.buttonStyle(.plain).offset(x:key.1,y:key.2)
                    .onHover {hovered = $0 ? id : nil}.accessibilityLabel("Botão K\(key.0)").help("K\(key.0): " + actionTitle(store.action(id)))
            }
        }.frame(width:430,height:250).rotationEffect(.degrees(Double(rotation)))
            .scaleEffect(rotation == 90 || rotation == 270 ? 0.85 : 1.0)
            .animation(.smooth(duration:0.25), value:selected)
    }
}

class AppDelegate:NSObject,NSApplicationDelegate,NSWindowDelegate {
    var store:Store?
    func applicationDidFinishLaunching(_ notification:Notification) {NSApp.activate(ignoringOtherApps:true); DispatchQueue.main.async {NSApp.windows.first?.delegate=self}}
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool {true}
    func confirmClose()->Bool {
        guard let s=store,s.dirty else{return true}
        let a=NSAlert();a.messageText="Salvar as alterações?";a.informativeText="Você tem atalhos que ainda não foram salvos.";a.addButton(withTitle:"Salvar");a.addButton(withTitle:"Cancelar");a.addButton(withTitle:"Descartar")
        switch a.runModal() {case .alertFirstButtonReturn:s.save();return !s.dirty;case .alertThirdButtonReturn:return true;default:return false}
    }
    func windowShouldClose(_ sender:NSWindow)->Bool {confirmClose()}
    func applicationShouldTerminate(_ sender:NSApplication)->NSApplication.TerminateReply {confirmClose() ? .terminateNow : .terminateCancel}
    // Quitting mid-measurement must not leave the driver half-calibrated.
    func applicationWillTerminate(_ notification:Notification) {CalibrationSession.shared.abandon()}
}

struct ConfiguratorApp:App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject var store=Store()
    @StateObject var display=DisplayStore()
    @StateObject var otd=OTDStore()
    @StateObject var calibration=CalibrationStore()
    var body:some Scene {
        Window("OpenXP-Pen",id:"main") {
            ContentView(store:store,display:display,otd:otd,calibration:calibration).onAppear{
                delegate.store=store
                calibration.afterMeasurement = {otd.load()}
            }
        }.defaultSize(width:1060,height:750)
            .commands {CommandGroup(replacing:.newItem){} }
    }
}
