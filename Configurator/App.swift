import SwiftUI
import AppKit

let accent = Color(red:0.38,green:0.90,blue:0.75)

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

struct ActionEditor: View {
    @Binding var action: [String:Any]
    @State private var recording = false
    func field(_ key:String,_ fallback:String = "") -> Binding<String> { Binding(get:{action[key] as? String ?? fallback},set:{action[key] = $0}) }
    var body: some View {
        VStack(alignment:.leading,spacing:16) {
            Picker("Ação",selection:Binding(get:{action["type"] as? String ?? "none"},set:{action["type"] = $0; recording = false; if $0 == "mediaKey",action["key"] == nil {action["key"] = "volume_up"}})) {
                Text("Atalho de teclado").tag("keystroke")
                Text("Alternar modos da rodinha").tag("wheelModeCycle")
                Text("Multimídia").tag("mediaKey")
                Text("Mostrar bateria").tag("battery")
                Text("Sem ação").tag("none")
                Text("Comando avançado").tag("shell")
            }
            switch action["type"] as? String {
            case "keystroke":
                VStack(alignment:.leading,spacing:10) {
                    Text("Atalho").font(.headline)
                    HStack {
                        TextField("Ex.: cmd+z",text:field("keystroke")).textFieldStyle(.roundedBorder).accessibilityLabel("Atalho de teclado")
                        Button(recording ? "Cancelar" : "Gravar atalho") { recording.toggle() }
                    }
                    if recording {
                        Text("Pressione a combinação no teclado…").foregroundStyle(accent)
                            .background(Recorder { action["keystroke"] = $0; recording = false }.frame(width:1,height:1))
                    }
                    Text("⌘ Command · ⇧ Shift · ⌥ Option · ⌃ Control").font(.caption).foregroundStyle(.secondary)
                }
                Menu("Escolher atalho comum") {
                    ForEach(["Desfazer|cmd+z","Refazer|shift+cmd+z","Pincel|b","Borracha|e","Mover tela|space","Salvar|cmd+s","Ocultar painéis|tab","Aumentar pincel|]","Diminuir pincel|[","Aumentar zoom|cmd+=","Diminuir zoom|cmd+-"],id:\.self) { option in
                        let pieces = option.split(separator:"|").map(String.init)
                        Button(pieces[0]) { action["keystroke"] = pieces[1] }
                    }
                }.fixedSize()
                Text("Os atalhos seguem o aplicativo em primeiro plano. Nos botões, Espaço fica pressionado enquanto você segura o botão. Outros atalhos e a rodinha enviam um toque.").font(.callout).foregroundStyle(.secondary)
            case "mediaKey":
                Picker("Controle",selection:field("key","volume_up")) {
                    ForEach(["volume_up|Aumentar volume","volume_down|Diminuir volume","mute|Silenciar","brightness_up|Aumentar brilho","brightness_down|Diminuir brilho","play_pause|Reproduzir / pausar","next|Próxima faixa","previous|Faixa anterior"],id:\.self) { s in
                        let p=s.split(separator:"|").map(String.init); Text(p[1]).tag(p[0])
                    }
                }
            case "wheelModeCycle": Text("Cada clique passa para o próximo modo, na ordem definida em Rodinha.").foregroundStyle(.secondary)
            case "shell":
                TextField("Comando",text:field("command")).textFieldStyle(.roundedBorder)
                Text("Executado ao pressionar o botão. Salvar não executa o comando.").font(.callout).foregroundStyle(.secondary)
            case "battery": Text("Requer um comando de sobreposição configurado no driver para mostrar a bateria.").foregroundStyle(.secondary)
            default: Text("Este botão não enviará nenhum atalho.").foregroundStyle(.secondary)
            }
        }.onDisappear { recording = false }
    }
}

enum WorkspaceSection: String, CaseIterable, Identifiable {
    case remote, area, pen, calibration, filters, display
    var id: String { rawValue }
    var title: String {
        switch self {
        case .remote: return "Controle"; case .area: return "Área"; case .pen: return "Caneta"
        case .calibration: return "Calibração"; case .filters: return "Filtros"; case .display: return "Tela"
        }
    }
    var heading: String {
        switch self {
        case .remote: return "Shortcut Remote"; case .area: return "Área de trabalho"
        case .pen: return "Caneta"; case .calibration: return "Calibração da caneta"
        case .filters: return "Filtros do driver"; case .display: return "Tela da mesa"
        }
    }
    var subtitle: String {
        switch self {
        case .remote: return "XP-Pen ACK05"
        case .display: return "XP-Pen Artist Ultra 16"
        default: return "OpenTabletDriver · XP-Pen Artist Ultra 16"
        }
    }
    var icon: String {
        switch self {
        case .remote: return "dial.medium.fill"; case .area: return "squareshape.dashed.squareshape"
        case .pen: return "pencil.tip"; case .calibration: return "scope"; case .filters: return "line.3.horizontal.decrease.circle"
        case .display: return "display"
        }
    }
    // Everything the OpenTabletDriver owns shares one edit-and-save cycle.
    var usesDriver: Bool { self == .area || self == .pen || self == .filters }
}

struct ContentView: View {
    @ObservedObject var store:Store
    @ObservedObject var display:DisplayStore
    @ObservedObject var otd:OTDStore
    @ObservedObject var calibration:CalibrationStore
    @State private var selected = "BTN_1"
    @State private var discard = false
    @State private var section:WorkspaceSection = .remote
    @AppStorage("remoteRotation") private var rotation = 0
    func title(_ id:String)->String { id == "DIAL" ? "Clique central" : id == "WHEEL" ? "Rodinha" : "Botão K\(id.dropFirst(4))" }
    var body: some View {
        VStack(spacing:0) {
            header
            Divider()
            Group {
                switch section {
                case .remote: remoteEditor
                case .area: OTDAreaView(store:otd)
                case .pen: OTDPenView(store:otd)
                case .calibration: CalibrationSectionView(store:calibration,otd:otd)
                case .filters: OTDFiltersView(store:otd)
                case .display: DisplayView(store:display)
                }
            }.frame(maxWidth:.infinity,maxHeight:.infinity)
            Divider()
            footer
        }.background(Color(white:0.075)).preferredColorScheme(.dark).frame(minWidth:960,minHeight:680)
        .onAppear { display.discover(); otd.load() }
        .alert("O driver recusou",isPresented:Binding(get:{otd.error != nil},set:{if !$0 {otd.error=nil}})) {Button("OK",role:.cancel) {otd.error=nil}} message:{Text(otd.error ?? "")}
        .alert("Não foi possível concluir",isPresented:Binding(get:{store.error != nil},set:{if !$0 {store.error=nil}})) {Button("OK",role:.cancel) {store.error=nil}} message:{Text(store.error ?? "")}
        .confirmationDialog("Descartar alterações e recarregar?",isPresented:$discard) {Button("Descartar alterações",role:.destructive){store.reload()}}
    }

    var header: some View {
        HStack(spacing:14) {
            Image(systemName:section.icon).font(.title).foregroundStyle(accent)
            VStack(alignment:.leading,spacing:4) {
                Text(section.heading).font(.system(size:20,weight:.semibold))
                Text(section.subtitle).font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            Picker("Seção",selection:$section) {
                ForEach(WorkspaceSection.allCases) { Text($0.title).tag($0) }
            }.pickerStyle(.segmented).labelsHidden().frame(width:480)
            Spacer()
            if section == .remote {
                Button("Recarregar") { if store.dirty {discard = true} else {store.reload()} }
                Button("Salvar alterações") {store.save()}.buttonStyle(.borderedProminent).tint(accent).foregroundStyle(.black).disabled(!store.dirty).keyboardShortcut("s",modifiers:.command)
            } else if section.usesDriver {
                Button("Descartar") {otd.discard()}.disabled(!otd.dirty || otd.busy)
                Button("Salvar alterações") {otd.save()}.buttonStyle(.borderedProminent).tint(accent).foregroundStyle(.black).disabled(!otd.dirty || otd.busy).keyboardShortcut("s",modifiers:.command)
            } else if section == .calibration {
                Button("Reler versões") {calibration.load()}.disabled(calibration.busy)
            } else {
                Button("Reler painel") {display.discover()}.disabled(display.busy)
            }
        }.padding(.horizontal,26).padding(.vertical,20)
    }

    var footer: some View {
        HStack {
            if section == .remote {
                Image(systemName:store.dirty ? "circle.fill" : "checkmark.circle").foregroundStyle(store.dirty ? Color.orange : accent)
                Text(store.message).font(.callout)
                Spacer()
                Button("Arquivo de configuração") {NSWorkspace.shared.activateFileViewerSelecting([store.url])}.buttonStyle(.link)
            } else if section.usesDriver {
                Image(systemName:otd.dirty ? "circle.fill" : "checkmark.circle").foregroundStyle(otd.dirty ? Color.orange : accent)
                Text(otd.message).font(.callout)
                if otd.windowOpen {
                    Spacer()
                    Label("A janela do OpenTabletDriver está aberta e sobrescreve tudo ao fechar",systemImage:"exclamationmark.triangle.fill")
                        .font(.callout).foregroundStyle(.orange)
                }
                Spacer()
            } else if section == .calibration {
                Image(systemName:calibration.installed == nil ? "exclamationmark.circle" : "checkmark.circle").foregroundStyle(calibration.installed == nil ? Color.orange : accent)
                Text(calibration.installed.map {"Instalada: versão \($0.number), de \($0.date)"} ?? "A calibragem instalada não está entre as versões guardadas").font(.callout)
                Spacer()
                Button("Pasta das medições") {NSWorkspace.shared.activateFileViewerSelecting([CalibrationScript.data])}.buttonStyle(.link)
            } else {
                Image(systemName:display.busy ? "circle.fill" : "checkmark.circle").foregroundStyle(display.busy ? Color.orange : accent)
                Text(display.message).font(.callout)
                Spacer()
            }
        }.padding(.horizontal,24).padding(.vertical,14)
    }

    var remoteEditor: some View {
            HStack(spacing:0) {
                VStack(alignment:.leading,spacing:0) {
                    HStack {
                        Picker("Orientação",selection:$rotation) {
                            Text("0°").tag(0);Text("90°").tag(90);Text("180°").tag(180);Text("270°").tag(270)
                        }.frame(width:160).help("Ajusta apenas a visualização à posição do seu controle")
                        Spacer()
                        Button { selected = "WHEEL" } label: {Label("Rodinha",systemImage:"dial.medium")}.tint(selected == "WHEEL" ? accent : nil)
                    }.padding(24)
                    Spacer(minLength:10)
                    RemoteDiagram(selected:$selected,rotation:rotation,store:store)
                        .frame(maxWidth:.infinity).frame(height:390)
                    Spacer(minLength:10)
                    VStack(alignment:.leading,spacing:12) {
                        Text("Clique em uma tecla para configurar").font(.headline)
                        Text("O aro seleciona a rodinha. O círculo interno seleciona o clique central.").foregroundStyle(.secondary).font(.callout)
                        HStack(spacing:8) {
                            ForEach(Array(store.modes.enumerated()),id:\.offset) { i, mode in
                                Button { selected="WHEEL" } label: {
                                    HStack(spacing:7) {Text("\(i+1)").foregroundStyle(accent);Text(mode["name"] as? String ?? "Modo")}
                                }.buttonStyle(.bordered)
                            }
                        }
                    }.padding(26)
                }.frame(minWidth:560,maxWidth:.infinity)
                Divider()
                ScrollView {
                    VStack(alignment:.leading,spacing:22) {
                        HStack {
                            Text(title(selected)).font(.system(size:22,weight:.semibold))
                            Spacer()
                            Image(systemName:selected == "WHEEL" ? "dial.medium" : "slider.horizontal.3").foregroundStyle(accent)
                        }
                        if selected == "WHEEL" { wheelEditor }
                        else {
                            Text(selected == "DIAL" ? "Ao clicar no centro da rodinha" : "Ao pressionar K\(selected.dropFirst(4))").foregroundStyle(.secondary)
                            Divider()
                            ActionEditor(action:Binding(get:{store.action(selected)},set:{store.setAction(selected,$0)})).id(selected)
                        }
                        Spacer(minLength:16)
                    }.padding(24).frame(maxWidth:.infinity,alignment:.leading)
                }.frame(width:370).background(Color(white:0.105))
            }
    }

    var wheelEditor: some View {
        VStack(alignment:.leading,spacing:24) {
            Text("A ordem abaixo é usada pela ação Alternar modos da rodinha.").foregroundStyle(.secondary)
            ForEach(store.modeIDs,id:\.self) { id in
                VStack(alignment:.leading,spacing:16) {
                    HStack {
                        TextField("Nome do modo",text:Binding(get:{store.mode(id)["name"] as? String ?? ""},set:{store.updateMode(id,field:"name",value:$0)})).font(.headline).textFieldStyle(.roundedBorder)
                        Button {store.moveModeUp(id)} label:{Image(systemName:"arrow.up")}.disabled(store.modeIDs.first == id).help("Mover modo para cima")
                        Button(role:.destructive) {store.removeMode(id)} label:{Image(systemName:"trash")}.help("Remover modo")
                    }
                    ForEach(["cw","ccw"],id:\.self) { direction in
                        VStack(alignment:.leading,spacing:12) {
                            Label(direction == "cw" ? "Sentido horário" : "Sentido anti-horário",systemImage:direction == "cw" ? "arrow.clockwise" : "arrow.counterclockwise").font(.headline)
                            ActionEditor(action:Binding(get:{store.mode(id)[direction] as? [String:Any] ?? ["type":"none"]},set:{store.updateMode(id,field:direction,value:$0)}))
                        }
                    }
                }
                Divider()
            }
            Button("Adicionar modo",systemImage:"plus") {store.addMode()}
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
            RoundedRectangle(cornerRadius:22).fill(Color(white:0.23))
                .overlay(RoundedRectangle(cornerRadius:22).stroke(Color(white:0.34),lineWidth:1))
                .frame(width:430,height:235).offset(x:0,y:10)
            VStack(spacing:3) {Text("XP").font(.system(size:17,weight:.bold));Text("PEN").font(.system(size:11,weight:.medium))}
                .foregroundStyle(Color(white:0.60)).position(x:87,y:192)
            Button {selected="WHEEL"} label: {
                Circle().fill(Color(white:0.10)).overlay(Circle().stroke(selected == "WHEEL" || hovered == "WHEEL" ? accent : accent.opacity(0.48),lineWidth:selected == "WHEEL" ? 3 : 1))
                    .overlay(Image(systemName:"arrow.trianglehead.2.clockwise.rotate.90").font(.system(size:65,weight:.ultraLight)).foregroundStyle(Color.white.opacity(0.12)))
            }.buttonStyle(.plain).frame(width:137,height:137).position(x:87,y:74).accessibilityLabel("Rodinha").help("Configurar modos da rodinha").onHover {hovered = $0 ? "WHEEL" : nil}
            Button {selected="DIAL"} label: {
                Circle().fill(selected == "DIAL" ? accent : Color(white:0.16)).overlay(Circle().stroke(accent.opacity(0.7),lineWidth:1))
                    .overlay(Circle().fill(Color.black.opacity(0.1)).padding(5))
            }.buttonStyle(.plain).frame(width:49,height:49).position(x:87,y:74).accessibilityLabel("Clique central").help("Clique central: " + actionTitle(store.action("DIAL")))
            ForEach(keys,id:\.0) { key in
                let id="BTN_\(key.0)"
                Button {selected=id} label: {
                    VStack(spacing:5) {
                        Text("K\(key.0)").font(.system(size:13,weight:.semibold))
                        Text(actionTitle(store.action(id))).font(.system(size:9)).lineLimit(1).minimumScaleFactor(0.7)
                    }.padding(.horizontal,4).frame(width:key.3,height:key.4)
                        .foregroundStyle(selected == id ? Color.black : Color.white)
                        .background(RoundedRectangle(cornerRadius:7).fill(selected == id ? accent : Color(white:hovered == id ? 0.22 : 0.14)))
                        .overlay(RoundedRectangle(cornerRadius:7).stroke(selected == id ? accent : accent.opacity(0.4),lineWidth:1))
                }.buttonStyle(.plain).offset(x:key.1,y:key.2)
                    .onHover {hovered = $0 ? id : nil}.accessibilityLabel("Botão K\(key.0)").help("K\(key.0): " + actionTitle(store.action(id)))
            }
        }.frame(width:430,height:250).rotationEffect(.degrees(Double(rotation)))
            .scaleEffect(rotation == 90 || rotation == 270 ? 0.85 : 1.12)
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
