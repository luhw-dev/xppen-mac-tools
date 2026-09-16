import SwiftUI
import AppKit
import IOKit.hid
import ApplicationServices

final class TouchMonitor: ObservableObject {
    @Published var status = "Leitura parada"
    @Published var lastGesture = "Nenhum toque recebido"
    @Published var running = false
    @Published var enabled = false
    @Published var reports = 0
    @Published var rawReports = 0
    @Published var reportInfo = "Aguardando dados do touchscreen"
    @Published var fingers = 0
    @Published var blockedMouseEvents = 0
    @Published var filterReady = false
    private let mouseFilter = TouchMouseFilter()
    @Published var two = UserDefaults.standard.string(forKey: "two") ?? "cmd+z"
    @Published var three = UserDefaults.standard.string(forKey: "three") ?? "shift+cmd+z"
    private var manager: IOHIDManager?
    private var recognizer = TapRecognizer()
    private var vendorDecoder = VendorTouchDecoder()
    private var startedInClip = false
    private var lastFrame = Date.distantPast
    private var watchdog: Timer?
    private let clipID = "jp.co.celsys.CLIPSTUDIOPAINT"

    var valid: Bool { KeyStroke(two) != nil && KeyStroke(three) != nil }
    init() {
        mouseFilter.shouldBlock = { [weak self] in
            guard let self else { return false }
            return self.running && self.enabled &&
                NSWorkspace.shared.frontmostApplication?.bundleIdentifier == self.clipID
        }
        mouseFilter.didBlock = { [weak self] in self?.blockedMouseEvents += 1 }
        mouseFilter.didFail = { [weak self] in
            self?.enabled = false
            self?.status = "Filtro interrompido; envio pausado. Ative novamente para continuar."
        }
    }
    func save() {
        guard valid else { return }
        UserDefaults.standard.set(two, forKey: "two")
        UserDefaults.standard.set(three, forKey: "three")
        enabled = false
        recognizer.reset()
        lastGesture = "Atalhos salvos; teste antes de ativar"
    }
    func stop() {
        enabled = false
        watchdog?.invalidate(); watchdog = nil
        if let m = manager {
            IOHIDManagerUnscheduleFromRunLoop(m, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
            IOHIDManagerClose(m, IOOptionBits(kIOHIDOptionsTypeNone))
        }
        manager = nil; running = false; fingers = 0
        recognizer.reset(); vendorDecoder.reset(); status = "Leitura parada"
    }
    func start() {
        stop()
        // Check only: permission requests remain explicit in System Settings.
        guard IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted else {
            status = "Autorize Gestos XP-Pen em Monitoração de Entrada nos Ajustes do Sistema."
            return
        }
        let m = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        manager = m
        IOHIDManagerSetDeviceMatching(m, [kIOHIDVendorIDKey:3823, kIOHIDProductIDKey:49920] as CFDictionary)
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterInputReportCallback(m, { context, result, _, _, _, bytes, size in
            guard result == kIOReturnSuccess, let context else { return }
            let model = Unmanaged<TouchMonitor>.fromOpaque(context).takeUnretainedValue()
            model.receive(Array(UnsafeBufferPointer(start:bytes, count:size)))
        }, ctx)
        IOHIDManagerRegisterDeviceMatchingCallback(m, { context, result, _, _ in
            guard let context, result == kIOReturnSuccess else { return }
            let model = Unmanaged<TouchMonitor>.fromOpaque(context).takeUnretainedValue()
            model.status = "Touchscreen conectado — teste dois e três dedos"
        }, ctx)
        IOHIDManagerRegisterDeviceRemovalCallback(m, { context, _, _, _ in
            guard let context else { return }
            let model = Unmanaged<TouchMonitor>.fromOpaque(context).takeUnretainedValue()
            model.enabled = false; model.recognizer.reset(); model.vendorDecoder.reset(); model.fingers = 0
            model.status = "Touchscreen desconectado"
        }, ctx)
        IOHIDManagerScheduleWithRunLoop(m, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        let result = IOHIDManagerOpen(m, IOOptionBits(kIOHIDOptionsTypeNone))
        guard result == kIOReturnSuccess else {
            stop(); status = "Não foi possível ler o touchscreen (\(result))."; return
        }
        running = true; status = "Procurando touchscreen da Artist Ultra 16…"
        filterReady = mouseFilter.start()
        if !filterReady { status = "Renove a permissão de Acessibilidade para bloquear os cliques do touchscreen." }
        watchdog = Timer.scheduledTimer(withTimeInterval:0.5, repeats:true) { [weak self] _ in
            guard let self, self.fingers > 0, Date().timeIntervalSince(self.lastFrame) > 1 else { return }
            self.recognizer.reset(); self.vendorDecoder.reset(); self.fingers = 0
        }
    }
    private func receive(_ bytes: [UInt8]) {
        rawReports += 1
        reportInfo = "Report \(bytes.first ?? 0) · \(bytes.count) bytes"
        // Bounded local diagnostic capture, touchscreen reports only; never keyboard data.
        if rawReports <= 500 {
            let line = String(format:"%.4f ",ProcessInfo.processInfo.systemUptime) + bytes.map { String(format:"%02x",$0) }.joined() + "\n"
            let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/Gestos-XP-Pen-reports.log")
            if rawReports == 1 { try? Data().write(to:url) }
            if let f = try? FileHandle(forWritingTo:url) { _ = try? f.seekToEnd(); try? f.write(contentsOf:Data(line.utf8)); try? f.close() }
        }
        guard let contacts = (bytes.first == 3 ? vendorDecoder.decode(bytes) : TouchReport.decode(bytes)) else {
            if bytes.first == 0x18 { recognizer.reset(); enabled = false; status = "Formato de toque inesperado; atalhos pausados." }
            return
        }
        reports += 1
        lastFrame = Date()
        if fingers == 0 && !contacts.isEmpty {
            startedInClip = NSWorkspace.shared.frontmostApplication?.bundleIdentifier == clipID
        }
        fingers = contacts.count
        guard let count = recognizer.update(contacts, at:ProcessInfo.processInfo.systemUptime) else { return }
        lastGesture = "Toque com \(count) dedos reconhecido"
        guard enabled, valid, startedInClip,
              filterReady,
              NSWorkspace.shared.frontmostApplication?.bundleIdentifier == clipID else { return }
        guard AXIsProcessTrusted() else {
            enabled = false; status = "Autorize Gestos XP-Pen em Acessibilidade para enviar os atalhos."; return
        }
        KeyStroke(count == 2 ? two : three)?.post()
        lastGesture = "Atalho enviado: \(count == 2 ? two : three)"
    }
}

struct GesturePanel: View {
    @ObservedObject var model: TouchMonitor
    var body: some View {
        VStack(alignment:.leading, spacing:20) {
            Label("Gestos no touchscreen", systemImage:"hand.tap").font(.title2.weight(.semibold))
            Text("Artist Ultra 16 · Clip Studio Paint").foregroundStyle(.secondary)
            Grid(alignment:.leading, horizontalSpacing:22, verticalSpacing:16) {
                GridRow {
                    Text("Toque com dois dedos")
                    TextField("cmd+z", text:$model.two).accessibilityLabel("Atalho de dois dedos")
                }
                GridRow {
                    Text("Toque com três dedos")
                    TextField("shift+cmd+z", text:$model.three).accessibilityLabel("Atalho de três dedos")
                }
            }.textFieldStyle(.roundedBorder)
            HStack {
                Text("⌘Z: desfazer · ⇧⌘Z: refazer").font(.callout).foregroundStyle(.secondary)
                Spacer()
                Button("Salvar atalhos") { model.save() }.disabled(!model.valid)
            }
            Divider()
            Text(model.status).fixedSize(horizontal:false,vertical:true)
            Text("\(model.fingers) dedos · \(model.rawReports) pacotes · \(model.reports) leituras reconhecidas").monospacedDigit().foregroundStyle(.secondary)
            Text(model.reportInfo).font(.caption).foregroundStyle(.secondary)
            Text(model.lastGesture).font(.headline)
            Text(model.filterReady ? "Filtro do touchscreen ativo · \(model.blockedMouseEvents) eventos de mouse bloqueados" : "Filtro de mouse aguardando Acessibilidade")
                .font(.caption).foregroundStyle(.secondary)
            HStack {
                Button(model.running ? "Parar leitura" : "Testar leitura dos dedos") {
                    if model.running { model.stop() } else { model.start() }
                }
                Spacer()
                Toggle("Enviar atalhos", isOn:$model.enabled).toggleStyle(.switch)
                    .disabled(!model.running || !model.valid || model.reports == 0 || !model.filterReady)
            }
            Text("Com o envio ativo no Clip Studio, o touchscreen serve para gestos: seus cliques e movimentos de mouse são filtrados. A caneta e o mouse físico continuam separados. Toque e retire os dedos rapidamente para desfazer ou refazer.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        }.padding(26).frame(width:560)
        .onChange(of:model.two) { _ in model.enabled = false }
        .onChange(of:model.three) { _ in model.enabled = false }
    }
}

@main struct GesturesApp: App {
    @StateObject private var model = TouchMonitor()
    var body: some Scene {
        WindowGroup("Gestos XP-Pen") { GesturePanel(model:model) }
            .windowResizability(.contentSize)
    }
}
