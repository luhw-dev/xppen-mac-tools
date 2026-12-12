import SwiftUI

struct DisplayView: View {
    @ObservedObject var store: DisplayStore

    var body: some View {
        switch store.status {
        case .searching:
            StatusPlaceholder(icon: nil, title: "Procurando o painel…", detail: store.message) { EmptyView() }
        case .unavailable:
            StatusPlaceholder(icon: "display.trianglebadge.exclamationmark", title: "Painel fora de alcance", detail: store.message) {
                Button("Procurar de novo") { store.discover() }
            }
        case .ready:
            form
        }
    }

    var form: some View {
        Form {
            if store.panels.count > 1 {
                Section {
                    Picker("Painel", selection: $store.selection) {
                        ForEach(store.panels) { Text($0.label).tag($0.index) }
                    }
                }
            }

            if !store.presets.isEmpty {
                Section {
                    ForEach(store.presets, id: \.self) { preset($0) }
                } header: { Text("Preset de cor") } footer: {
                    Text("Trocar o preset recarrega os ganhos de cor guardados nele.")
                }
            }

            Section {
                ForEach(store.controls) { control in
                    LabeledContent {
                        HStack(spacing: 10) {
                            Slider(value: store.binding(for: control.code), in: 0...Double(control.maximum), step: 1)
                                .frame(minWidth: 180, maxWidth: 260).disabled(store.busy)
                            Text("\(control.value)").monospacedDigit().foregroundStyle(.secondary).frame(width: 34, alignment: .trailing)
                        }
                    } label: {
                        Label(control.label, systemImage: control.icon)
                    }
                }
            } header: { Text("Imagem") } footer: {
                if let value = store.preset, !ColorPreset.storesGains(value) {
                    Text("Os ganhos de cor pertencem ao preset atual. Para guardar os seus, escolha um preset Personalizado.")
                }
            }

            Section {
                Button("Voltar ao estado de quando abri o app") { store.restoreOpeningState() }
                    .disabled(!store.canRestore || store.busy)
            } footer: {
                Text("O painel guarda esses valores na própria memória, então valem para qualquer computador ligado nele.")
            }
        }.sectionForm()
    }

    func preset(_ value: UInt8) -> some View {
        let chosen = store.preset == value
        return Button { store.apply(preset: value) } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(ColorPreset.name(value)).foregroundStyle(Palette.ink)
                    Text(ColorPreset.note(value)).font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                if chosen { Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(accent) }
            }.contentShape(Rectangle())
        }.buttonStyle(.plain).disabled(store.busy)
            .help(ColorPreset.storesGains(value) ? "Preset editável: os ganhos de R, G e B ficam salvos nele" : ColorPreset.note(value))
    }
}
