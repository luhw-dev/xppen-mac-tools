import SwiftUI

struct DisplayView: View {
    @ObservedObject var store: DisplayStore

    var body: some View {
        Group {
            switch store.status {
            case .searching: centered(icon: "display", title: "Procurando o painel…", detail: store.message, spinner: true)
            case .unavailable: unavailable
            case .ready: editor
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    func centered(icon: String, title: String, detail: String, spinner: Bool = false) -> some View {
        VStack(spacing: 14) {
            if spinner { ProgressView().controlSize(.large) }
            else { Image(systemName: icon).font(.system(size: 44, weight: .ultraLight)).foregroundStyle(accent) }
            Text(title).font(.system(size: 18, weight: .semibold))
            Text(detail).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 420)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    var unavailable: some View {
        VStack(spacing: 18) {
            centered(icon: "display.trianglebadge.exclamationmark", title: "Painel fora de alcance", detail: store.message)
            Button("Procurar de novo") { store.discover() }.buttonStyle(.borderedProminent).tint(accent).foregroundStyle(.black)
        }
    }

    var editor: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                if store.panels.count > 1 {
                    Picker("Painel", selection: $store.selection) {
                        ForEach(store.panels) { Text($0.label).tag($0.index) }
                    }.frame(maxWidth: 420).padding(.horizontal, 26).padding(.top, 22)
                }
                if store.presets.isEmpty {
                    centered(icon: "paintpalette", title: "Sem presets neste painel",
                             detail: "Este painel não expõe o seletor de presets, mas os ajustes à direita continuam valendo.")
                } else {
                    Text("Preset de cor").font(.headline).padding(.horizontal, 26).padding(.top, 22)
                    Text("Trocar o preset recarrega os ganhos de cor guardados nele.")
                        .font(.callout).foregroundStyle(.secondary).padding(.horizontal, 26).padding(.top, 2)
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 12)], spacing: 12) {
                            ForEach(store.presets, id: \.self) { card($0) }
                        }.padding(26)
                    }
                }
            }.frame(minWidth: 560, maxWidth: .infinity)
            Divider()
            ScrollView { sliders.padding(24) }.frame(width: 370).background(Color(white: 0.105))
        }
    }

    func card(_ value: UInt8) -> some View {
        let chosen = store.preset == value
        return Button { store.apply(preset: value) } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: chosen ? "largecircle.fill.circle" : "circle")
                    .foregroundStyle(chosen ? Color.black : accent.opacity(0.7))
                VStack(alignment: .leading, spacing: 4) {
                    Text(ColorPreset.name(value)).font(.system(size: 14, weight: .semibold))
                    Text(ColorPreset.note(value)).font(.caption).foregroundStyle(chosen ? Color.black.opacity(0.7) : .secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }.padding(14).frame(maxWidth: .infinity, alignment: .leading)
                .foregroundStyle(chosen ? Color.black : Color.white)
                .background(RoundedRectangle(cornerRadius: 9).fill(chosen ? accent : Color(white: 0.14)))
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(chosen ? accent : accent.opacity(0.35), lineWidth: 1))
        }.buttonStyle(.plain).disabled(store.busy)
            .help(ColorPreset.storesGains(value) ? "Preset editável: os ganhos de R, G e B ficam salvos nele" : ColorPreset.note(value))
    }

    var sliders: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack {
                Text("Ajustes do painel").font(.system(size: 22, weight: .semibold))
                Spacer()
                Image(systemName: "slider.horizontal.3").foregroundStyle(accent)
            }
            if let value = store.preset, !ColorPreset.storesGains(value) {
                Label("Os ganhos de cor pertencem ao preset atual. Para guardar os seus, escolha um preset Personalizado.",
                      systemImage: "info.circle").font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            ForEach(store.controls) { control in
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Label(control.label, systemImage: control.icon).font(.headline)
                        Spacer()
                        Text("\(control.value)").font(.system(size: 13, weight: .medium, design: .monospaced)).foregroundStyle(accent)
                    }
                    Slider(value: store.binding(for: control.code), in: 0...Double(control.maximum), step: 1)
                        .tint(accent).disabled(store.busy)
                }
            }
            Divider()
            Button("Voltar ao estado de quando abri o app") { store.restoreOpeningState() }
                .buttonStyle(.bordered).disabled(!store.canRestore || store.busy)
            Text("O painel guarda esses valores na própria memória, então eles valem para qualquer computador ligado nele.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 16)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
