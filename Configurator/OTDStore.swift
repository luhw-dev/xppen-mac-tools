import Foundation
import Combine

struct TabletSize: Equatable { let width: Double; let height: Double }

// Edits are held here and only reach the driver when you save, which mirrors the
// remote's editor and keeps a dragged slider from rewriting the driver forty
// times a second.
final class OTDStore: ObservableObject {
    enum Status: Equatable { case loading, unavailable(String), ready }

    @Published private(set) var status: Status = .loading
    @Published private(set) var dirty = false
    @Published private(set) var message = ""
    @Published private(set) var busy = false
    @Published var error: String?
    @Published private(set) var filterNames: [String: String] = [:]
    @Published private(set) var bindingTypes: [OTDParse.Listed] = []
    @Published private(set) var screens: [OTDParse.Screen] = []
    @Published private(set) var tabletSize: TabletSize?
    @Published private(set) var windowOpen = false
    @Published private(set) var pens = PenProfileFile()

    private(set) var document: OTDDocument?
    private var baseline: OTDDocument?
    private let queue = DispatchQueue(label: "local.xppen.otd")

    func load() {
        busy = true
        queue.async { [weak self] in
            guard let self else { return }
            guard OTDClient.locateConsole() != nil else { return self.fail("O OpenTabletDriver não foi encontrado neste Mac.") }
            guard OTDClient.daemonRunning else {
                return self.fail("O driver do OpenTabletDriver não está rodando. Sem ele a caneta não responde e nada aqui pode ser lido.")
            }
            do {
                let snapshot = try OTDClient.snapshot()
                let names = OTDClient.filterNames()
                let bindings = OTDClient.bindingTypes()
                let displays = OTDClient.displays()
                let size = OTDClient.tabletSize()
                let window = OTDClient.windowRunning
                let saved = PenProfiles.load()
                DispatchQueue.main.async {
                    self.pens = saved
                    self.document = snapshot; self.baseline = snapshot
                    self.filterNames = names; self.bindingTypes = bindings; self.screens = displays
                    self.tabletSize = size.map { TabletSize(width: $0.width, height: $0.height) }
                    self.windowOpen = window
                    self.dirty = false; self.busy = false; self.status = .ready
                    self.message = "Configuração lida do driver"
                }
            } catch { self.fail(error.localizedDescription) }
        }
    }

    /// Relaunches the daemon, then reads it again. Unsaved edits are dropped by the reload.
    func restartDriver() {
        busy = true; message = "Reiniciando o driver…"
        queue.async { [weak self] in
            guard let self else { return }
            do { try OTDClient.restartDaemon() }
            catch {
                DispatchQueue.main.async { self.busy = false; self.error = error.localizedDescription; self.message = "O driver não foi reiniciado" }
                return
            }
            DispatchQueue.main.async { self.load() }
        }
    }

    private func fail(_ reason: String) {
        DispatchQueue.main.async { self.status = .unavailable(reason); self.busy = false; self.message = reason }
    }

    func edit(_ body: (inout OTDDocument) -> Void) {
        guard var working = document else { return }
        body(&working)
        document = working
        dirty = true
        message = "Alterações não salvas"
        objectWillChange.send()
    }

    func discard() {
        document = baseline; dirty = false; message = "Alterações descartadas"
        objectWillChange.send()
    }

    func save() {
        guard let edited = document, let baseline else { return }
        busy = true; message = "Aplicando no driver…"
        queue.async { [weak self] in
            guard let self else { return }
            do {
                try OTDClient.commit(edited, verifying: baseline)
                let fresh = try OTDClient.snapshot()
                let window = OTDClient.windowRunning
                DispatchQueue.main.async {
                    self.document = fresh; self.baseline = fresh
                    self.dirty = false; self.busy = false; self.windowOpen = window
                    self.message = "Salvo e aplicado — a caneta já está usando"
                }
            } catch {
                DispatchQueue.main.async {
                    self.busy = false; self.error = error.localizedDescription
                    self.message = "Nada foi salvo"
                }
            }
        }
    }

    // MARK: pen models

    /// Loads the pen settings of a saved model into the editor. It still takes a
    /// save to reach the driver, like every other edit in these sections.
    func usePen(_ name: String) {
        guard let profile = pens.profiles.first(where: { $0.name == name }) else { return }
        edit { PenProfiles.apply(profile, to: &$0) }
        pens.active = name
        persistPens()
        message = "Modelo \(name) carregado — salve para aplicar"
    }

    func capturePen(named name: String) {
        guard let document else { return }
        let unique = PenProfiles.uniqueName(name.trimmingCharacters(in: .whitespaces), in: pens.profiles)
        guard !unique.isEmpty else { return }
        pens.profiles.append(PenProfiles.capture(from: document, named: unique,
                                                 artwork: PenArtwork.catalogue.first { unique.localizedCaseInsensitiveContains($0.name) }?.id))
        pens.active = unique
        persistPens()
        message = "Modelo \(unique) criado com os ajustes atuais"
    }

    func updatePen(_ name: String) {
        guard let document, let slot = pens.profiles.firstIndex(where: { $0.name == name }) else { return }
        pens.profiles[slot] = PenProfiles.capture(from: document, named: name,
                                                  artwork: pens.profiles[slot].artwork)
        persistPens()
        message = "Modelo \(name) atualizado com os ajustes atuais"
    }

    func removePen(_ name: String) {
        pens.profiles.removeAll { $0.name == name }
        if pens.active == name { pens.active = nil }
        persistPens()
        message = "Modelo \(name) removido"
    }

    func setArtwork(_ artwork: String?, for name: String) {
        guard let slot = pens.profiles.firstIndex(where: { $0.name == name }) else { return }
        pens.profiles[slot].artwork = artwork
        persistPens()
    }

    var activePen: PenProfile? { pens.profiles.first { $0.name == pens.active } }

    private func persistPens() {
        do { try PenProfiles.save(pens) } catch { self.error = error.localizedDescription }
    }

    func name(ofFilter path: String) -> String { filterNames[path] ?? path }
    func name(ofBinding path: String?) -> String {
        guard let path else { return "Nada" }
        return bindingTypes.first { $0.path == path }?.name ?? path
    }
}
