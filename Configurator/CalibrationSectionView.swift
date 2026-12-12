import SwiftUI

struct CalibrationVersion: Decodable, Identifiable {
    let number: Int; let measured: String; let note: String; let rmsPx: Double?; let tilt: Bool; let installed: Bool
    var id: Int { number }
    var date: String {
        guard let d = ISO8601DateFormatter().date(from: measured) else { return String(measured.prefix(16)) }
        let f = DateFormatter(); f.dateFormat = "dd/MM/yyyy HH:mm"; return f.string(from: d)
    }
}

final class CalibrationStore: ObservableObject {
    @Published private(set) var versions: [CalibrationVersion] = []
    @Published private(set) var busy = false
    /// What the last action said — a measurement's result table can be long.
    @Published private(set) var message = ""
    @Published var error: String?

    var installed: CalibrationVersion? { versions.first(where: \.installed) }

    init() {
        CalibrationSession.shared.onFinish = { [weak self] message in
            self?.load(message: message)
            self?.afterMeasurement?()
        }
    }
    /// The driver section reloads after a measurement changed its settings.
    var afterMeasurement: (() -> Void)?

    private func background(_ work: @escaping () throws -> String, done: @escaping (String) -> Void = { _ in }) {
        busy = true
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Result { try work() }
            DispatchQueue.main.async {
                self.busy = false
                switch result {
                case .success(let text): done(text)
                case .failure(let e): self.error = e.localizedDescription
                }
            }
        }
    }

    func load(message: String? = nil) {
        if let message { self.message = message }
        background({ try CalibrationScript.run("versions", "json") }) { json in
            self.versions = (try? JSONDecoder().decode([CalibrationVersion].self, from: Data(json.utf8))) ?? []
        }
    }

    func use(_ version: CalibrationVersion) {
        background({ try CalibrationScript.run("use", String(version.number)) }) { self.load(message: $0) }
    }

    func saveInstalled() {
        background({ try CalibrationScript.run("save", "guardada pelo OpenXP-Pen") }) { self.load(message: $0) }
    }

    func measure(_ make: @escaping () -> NSView) {
        do { try CalibrationSession.shared.start(make) } catch { self.error = error.localizedDescription }
    }
}

struct CalibrationSectionView: View {
    @ObservedObject var store: CalibrationStore
    @ObservedObject var otd: OTDStore

    var blocked: String? {
        if otd.dirty { return "Salve ou descarte as alterações do driver antes de medir: a calibragem mexe nas mesmas configurações." }
        if otd.windowOpen { return "Feche a janela do OpenTabletDriver antes: ao sair ela regrava uma cópia antiga por cima da calibragem." }
        return nil
    }

    var body: some View {
        Form {
            Section("Instalada") {
                if let v = store.installed {
                    LabeledContent("Versão", value: "\(v.number) · \(v.date)")
                    LabeledContent("Verificação", value: v.rmsPx.map { String(format: "%.1f px de erro médio", $0) } ?? "sem verificação")
                    LabeledContent("Pegada", value: v.tilt ? "corrigida pela inclinação" : "sem correção de inclinação")
                } else {
                    Text("A calibragem instalada não está entre as versões guardadas.").foregroundStyle(.secondary)
                    Button("Guardar a instalada como versão") { store.saveInstalled() }.disabled(store.busy)
                }
            }

            Section {
                measure("Calibrar a tela inteira", button: "Calibrar…", prominent: true,
                        detail: "Inclinação em 3 cruzes, com 5 pegadas cada; posição em 9 cruzes, do jeito que você desenha; e verificação. Vira uma versão nova se passar.") {
                    CalibrationView(frame: .zero)
                }
                measure("Conferir as pegadas", button: "Conferir…",
                        detail: "O erro de cada pegada no centro e perto das bordas, com a calibragem atual. Não muda nada.") {
                    CalibrationGripView(frame: .zero)
                }
                measure("Medir a borda de cima", button: "Medir…",
                        detail: "O desvio na faixa do topo, que a grade da calibragem não cobre. Não muda nada.") {
                    CalibrationEdgeView(frame: .zero)
                }
            } header: { Text("Medir") } footer: {
                if let blocked { Label(blocked, systemImage: "exclamationmark.triangle").foregroundStyle(.orange) }
                else { Text("As medições abrem em tela cheia na mesa, com o cursor escondido: olhe para a ponta da caneta. Esc cancela.") }
            }

            if !store.message.isEmpty {
                Section("Último resultado") {
                    Text(store.message).font(.system(size: 11, design: .monospaced)).textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Section {
                ForEach(store.versions.reversed()) { version($0) }
                if store.versions.isEmpty { Text("Nenhuma versão guardada ainda.").foregroundStyle(.secondary) }
            } header: { Text("Versões") } footer: {
                HStack {
                    Text("Voltar a uma versão guarda a atual antes.")
                    Spacer()
                    Button("Mostrar a pasta das medições") { NSWorkspace.shared.activateFileViewerSelecting([CalibrationScript.data]) }
                        .buttonStyle(.link)
                }
            }
        }
        .sectionForm()
        .onAppear { store.load() }
        .alert("A calibragem não concluiu", isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })) {
            Button("OK", role: .cancel) { store.error = nil }
        } message: { Text(store.error ?? "") }
    }

    func measure(_ title: String, button: String, prominent: Bool = false, detail: String, make: @escaping () -> NSView) -> some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                Text(detail).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Group {
                Button(button) { store.measure(make) }.glassButton(prominent: prominent)
            }.disabled(store.busy || blocked != nil)
        }.padding(.vertical, 2)
    }

    func version(_ v: CalibrationVersion) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text("Versão \(v.number)").fontWeight(v.installed ? .semibold : .regular)
                    Text(v.date).foregroundStyle(.secondary).monospacedDigit()
                    if v.tilt {
                        Text("inclinação").font(.caption2.weight(.medium)).padding(.horizontal, 6).padding(.vertical, 1)
                            .background(Capsule().fill(Color.orange.opacity(0.18))).foregroundStyle(.orange)
                    }
                }
                Text((v.rmsPx.map { String(format: "verificação %.1f px", $0) } ?? "sem verificação") + " · " + v.note)
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            if v.installed {
                Label("Em uso", systemImage: "checkmark.circle.fill").labelStyle(.titleAndIcon).foregroundStyle(accent).font(.callout)
            } else {
                Button("Usar") { store.use(v) }.glassButton().disabled(store.busy || CalibrationSession.shared.active)
            }
        }.padding(.vertical, 2)
    }
}
