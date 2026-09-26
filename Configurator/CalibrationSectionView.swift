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

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Versões").font(.headline).padding(.horizontal, 26).padding(.top, 22)
                Text("Cada calibragem instalada fica guardada. Toque numa para voltar a ela; a atual é guardada antes.")
                    .font(.callout).foregroundStyle(.secondary).padding(.horizontal, 26).padding(.top, 2)
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(store.versions.reversed()) { card($0) }
                        if store.versions.isEmpty {
                            Text("Nenhuma versão guardada ainda.").foregroundStyle(.secondary).padding(.top, 30)
                        }
                    }.padding(26)
                }
                HStack {
                    Button("Guardar a instalada como versão") { store.saveInstalled() }.disabled(store.busy)
                    Spacer()
                    if store.busy { ProgressView().controlSize(.small) }
                }.padding(.horizontal, 26).padding(.bottom, 18)
            }.frame(minWidth: 520, maxWidth: .infinity)
            Divider()
            ScrollView { actions.padding(24) }.frame(width: 400).background(Color(white: 0.105))
        }
        .onAppear { store.load() }
        .alert("A calibragem não concluiu", isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })) {
            Button("OK", role: .cancel) { store.error = nil }
        } message: { Text(store.error ?? "") }
    }

    func card(_ v: CalibrationVersion) -> some View {
        Button { if !v.installed { store.use(v) } } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: v.installed ? "largecircle.fill.circle" : "circle")
                    .foregroundStyle(v.installed ? Color.black : accent.opacity(0.7))
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Versão \(v.number)").font(.system(size: 14, weight: .semibold))
                        Text(v.date).font(.system(size: 13)).monospacedDigit()
                        if v.tilt { Text("inclinação").font(.caption.weight(.semibold)).padding(.horizontal, 6).padding(.vertical, 1)
                            .background(Capsule().stroke(v.installed ? Color.black.opacity(0.5) : accent.opacity(0.6))) }
                    }
                    Text((v.rmsPx.map { String(format: "verificação %.1f px", $0) } ?? "sem verificação") + " · " + v.note)
                        .font(.caption).foregroundStyle(v.installed ? Color.black.opacity(0.7) : .secondary)
                }
                Spacer(minLength: 0)
                if v.installed { Text("em uso").font(.caption.weight(.semibold)) }
            }.padding(14).frame(maxWidth: .infinity, alignment: .leading)
                .foregroundStyle(v.installed ? Color.black : Color.white)
                .background(RoundedRectangle(cornerRadius: 9).fill(v.installed ? accent : Color(white: 0.14)))
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(v.installed ? accent : accent.opacity(0.35), lineWidth: 1))
        }.buttonStyle(.plain).disabled(store.busy || CalibrationSession.shared.active)
    }

    var blocked: String? {
        if otd.dirty { return "Salve ou descarte as alterações do driver antes de medir: a calibragem mexe nas mesmas configurações." }
        if otd.windowOpen { return "Feche a janela do OpenTabletDriver antes: ao sair ela regrava uma cópia antiga por cima da calibragem." }
        return nil
    }

    var actions: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Medir").font(.headline)
            if let blocked { Label(blocked, systemImage: "exclamationmark.triangle").font(.callout).foregroundStyle(.orange) }
            action("Calibrar a tela inteira", icon: "scope",
                   detail: "Inclinação em 3 cruzes (5 pegadas cada), posição em 9 cruzes do jeito que você desenha, e verificação. Vira uma versão nova se passar.",
                   primary: true) { store.measure { CalibrationView(frame: .zero) } }
            action("Conferir as pegadas", icon: "hand.draw",
                   detail: "Mede o erro de cada pegada no centro e perto das bordas, com a calibragem atual. Não muda nada.") {
                store.measure { CalibrationGripView(frame: .zero) }
            }
            action("Medir a borda de cima", icon: "arrow.up.to.line",
                   detail: "Mede o desvio na faixa do topo, que a grade da calibragem não cobre. Não muda nada.") {
                store.measure { CalibrationEdgeView(frame: .zero) }
            }
            if !store.message.isEmpty {
                Divider()
                Text("Último resultado").font(.headline)
                Text(store.message).font(.system(size: 11, design: .monospaced)).textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    func action(_ title: String, icon: String, detail: String, primary: Bool = false, run: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Button(action: run) { Label(title, systemImage: icon).frame(maxWidth: .infinity, alignment: .leading) }
                .controlSize(.large)
                .buttonStyle(.borderedProminent).tint(primary ? accent : Color(white: 0.22))
                .foregroundStyle(primary ? Color.black : Color.white)
                .disabled(store.busy || blocked != nil)
            Text(detail).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
}
