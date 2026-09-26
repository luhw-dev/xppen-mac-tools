import Foundation
import Combine
import SwiftUI

struct PanelInfo: Identifiable, Equatable {
    let index: Int
    let name: String
    let model: String
    let supportsPresets: Bool
    var id: Int { index }
    var displayName: String {
        if !name.isEmpty { return name }
        return model.isEmpty ? "Painel \(index + 1)" : "Painel \(index + 1) · \(model)"
    }
    var label: String { supportsPresets ? displayName : "\(displayName) — sem presets" }
    // XP-Pen Artist panels report an MD-prefixed product name (MD160UH on the Ultra 16).
    var looksLikeTablet: Bool { name.hasPrefix("MD") }
}

struct DisplayControl: Identifiable, Equatable {
    let code: UInt8
    let label: String
    let icon: String
    var value: Int
    var maximum: Int
    var id: UInt8 { code }
}

// Talks to the panel over DDC. Every read and write happens on `queue`;
// only the published mirror of the panel's state lives on the main thread.
final class DisplayStore: ObservableObject {
    enum Status: Equatable { case searching, unavailable, ready }

    @Published private(set) var status: Status = .searching
    @Published private(set) var panels: [PanelInfo] = []
    @Published private(set) var presets: [UInt8] = []
    @Published private(set) var preset: UInt8?
    @Published private(set) var controls: [DisplayControl] = []
    @Published private(set) var message = ""
    @Published private(set) var busy = false
    @Published var selection = 0 { didSet { if selection != oldValue { rememberSelection(); load() } } }

    static let rememberedPanelKey = "displayPanelName"

    private let queue = DDCQueue.shared
    private let coalescer = DDCWriteCoalescer()
    private var displays: [DDCDisplay] = []
    private var opening: [Int: (preset: UInt8?, controls: [UInt8: Int])] = [:]

    private static let layout: [(code: UInt8, label: String, icon: String)] = [
        (DDC.VCP.brightness, "Brilho", "sun.max"),
        (DDC.VCP.contrast, "Contraste", "circle.lefthalf.filled"),
        (DDC.VCP.redGain, "Ganho de vermelho", "r.square"),
        (DDC.VCP.greenGain, "Ganho de verde", "g.square"),
        (DDC.VCP.blueGain, "Ganho de azul", "b.square")
    ]

    var current: DDCDisplay? { displays.indices.contains(selection) ? displays[selection] : nil }
    var canRestore: Bool { opening[selection] != nil }

    private func rememberSelection() {
        guard let name = panels.first(where: { $0.index == selection })?.name, !name.isEmpty else { return }
        UserDefaults.standard.set(name, forKey: Self.rememberedPanelKey)
    }

    func discover() {
        status = .searching; message = "Procurando o painel…"
        queue.async { [weak self] in
            guard let self else { return }
            let found = DDCDisplay.externalDisplays()
            let info = found.map { PanelInfo(index: $0.index, name: $0.name, model: $0.capabilities.model ?? "",
                                             supportsPresets: $0.capabilities.supportsColorPresets) }
            DispatchQueue.main.async {
                self.displays = found
                self.panels = info
                guard !info.isEmpty else {
                    self.status = .unavailable
                    self.message = "Nenhum painel respondeu por DDC. Confira se a mesa está ligada e conectada por USB-C."
                    return
                }
                // Reopen on the panel chosen last time; otherwise pick the tablet,
                // since an ordinary external monitor also answers DDC.
                let remembered = UserDefaults.standard.string(forKey: Self.rememberedPanelKey)
                let preferred = info.first(where: { !$0.name.isEmpty && $0.name == remembered })?.index
                    ?? info.first(where: { $0.looksLikeTablet && $0.supportsPresets })?.index
                    ?? info.first(where: { $0.supportsPresets })?.index
                    ?? 0
                if self.selection == preferred { self.rememberSelection(); self.load() } else { self.selection = preferred }
            }
        }
    }

    func load() {
        guard let display = current else { return }
        busy = true; message = "Lendo o painel…"
        queue.async { [weak self] in
            guard let self else { return }
            let caps = display.capabilities
            let presetValues = caps.values(for: DDC.VCP.colorPreset)
            let currentPreset = presetValues.isEmpty ? nil : display.get(DDC.VCP.colorPreset).map { UInt8($0.current & 0xFF) }
            var readings: [DisplayControl] = []
            for item in Self.layout where caps.supports(item.code) {
                guard let reading = display.get(item.code) else { continue }
                readings.append(DisplayControl(code: item.code, label: item.label, icon: item.icon,
                                               value: reading.current, maximum: max(reading.maximum, 1)))
            }
            DispatchQueue.main.async {
                guard self.current === display else { return }   // selection moved while we read
                self.presets = presetValues
                self.preset = currentPreset
                self.controls = readings
                self.busy = false
                if presetValues.isEmpty && readings.isEmpty {
                    self.status = .unavailable
                    self.message = "O painel respondeu, mas não expôs nenhum controle de cor."
                } else {
                    self.status = .ready
                    self.message = "Ajustes gravados no próprio painel — sobrevivem a reiniciar o Mac."
                }
                if self.opening[display.index] == nil {
                    self.opening[display.index] = (currentPreset, Dictionary(uniqueKeysWithValues: readings.map { ($0.code, $0.value) }))
                }
            }
        }
    }

    func apply(preset value: UInt8) {
        guard let display = current, preset != value else { return }
        preset = value; busy = true
        message = "Mudando para \(ColorPreset.name(value))…"
        // A preset carries its own gains, so re-read everything once it lands.
        coalescer.submit(DDC.VCP.colorPreset, Int(value), to: display) { [weak self] in self?.load() }
    }

    func binding(for code: UInt8) -> Binding<Double> {
        Binding(get: { [weak self] in Double(self?.controls.first(where: { $0.code == code })?.value ?? 0) },
                set: { [weak self] newValue in
                    guard let self, let display = self.current,
                          let slot = self.controls.firstIndex(where: { $0.code == code }) else { return }
                    let rounded = Int(newValue.rounded())
                    guard self.controls[slot].value != rounded else { return }
                    self.controls[slot].value = rounded
                    self.coalescer.submit(code, rounded, to: display)
                })
    }

    func restoreOpeningState() {
        guard let display = current, let snapshot = opening[selection] else { return }
        busy = true; message = "Voltando ao estado de quando o app abriu…"
        for (code, value) in snapshot.controls {
            if let slot = controls.firstIndex(where: { $0.code == code }) { controls[slot].value = value }
            coalescer.submit(code, value, to: display)
        }
        if let value = snapshot.preset {
            preset = value
            coalescer.submit(DDC.VCP.colorPreset, Int(value), to: display) { [weak self] in self?.load() }
        } else {
            load()
        }
    }
}
