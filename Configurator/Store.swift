import Foundation
import Combine

struct UIError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

final class Store: ObservableObject {
    @Published var document: [String: Any] = [:]
    @Published var modeIDs: [UUID] = []
    @Published var dirty = false
    @Published var message = ""
    @Published var error: String?
    let url: URL
    var baseline = Data()
    init(url: URL = Config.defaultURL) { self.url = url; reload() }
    var buttons: [String: [String: Any]] { document["buttons"] as? [String: [String: Any]] ?? [:] }
    var modes: [[String: Any]] { document["wheelModes"] as? [[String: Any]] ?? [] }
    func reload() {
        do {
            let data = try Data(contentsOf: url)
            _ = try JSONDecoder().decode(Config.self, from: data)
            guard let dict = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw UIError(message: "Configuração inválida.") }
            modeIDs = (dict["wheelModes"] as? [[String:Any]] ?? []).map { _ in UUID() }; document = dict; baseline = data; dirty = false; message = "Configuração carregada"; error = nil
        } catch { self.error = error.localizedDescription }
    }
    func changed() { dirty = true; message = "Alterações não salvas" }
    func action(_ id: String) -> [String: Any] { buttons[id] ?? ["type":"none"] }
    func setAction(_ id: String, _ action: [String: Any]) {
        guard !NSDictionary(dictionary: self.action(id)).isEqual(to: action) else { return }
        var all = buttons; all[id] = action; document["buttons"] = all; changed()
    }
    func mode(_ id:UUID) -> [String:Any] {
        guard let i = modeIDs.firstIndex(of:id), modes.indices.contains(i) else { return [:] }
        return modes[i]
    }
    func updateMode(_ id:UUID, field:String, value:Any) {
        guard let i = modeIDs.firstIndex(of:id), modes.indices.contains(i) else { return }
        var m = modes; m[i][field] = value; document["wheelModes"] = m; changed()
    }
    func addMode() {
        var m = modes; m.append(["name":"Novo modo","cw":["type":"none"],"ccw":["type":"none"]])
        modeIDs.append(UUID()); document["wheelModes"] = m; changed()
    }
    func removeMode(_ id:UUID) {
        guard let i = modeIDs.firstIndex(of:id), modes.indices.contains(i) else { return }
        var m = modes; m.remove(at:i); modeIDs.remove(at:i); document["wheelModes"] = m; changed()
    }
    func moveModeUp(_ id:UUID) {
        guard let i = modeIDs.firstIndex(of:id), i > 0, modes.indices.contains(i) else { return }
        var m = modes; m.swapAt(i,i-1); modeIDs.swapAt(i,i-1); document["wheelModes"] = m; changed()
    }
    func validate(_ a: [String: Any], _ location: String) throws {
        let type = a["type"] as? String ?? "none"
        if type == "keystroke" {
            let spec = a["keystroke"] as? String ?? ""
            let modifiers = Set(["cmd","command","opt","alt","option","ctrl","control","shift"])
            let keys = spec.split(separator: "+").map { $0.trimmingCharacters(in: .whitespaces).lowercased() }.filter { !modifiers.contains($0) }
            guard keys.count == 1, KeyStroke(spec) != nil else { throw UIError(message: "\(location): escolha uma tecla válida, com modificadores opcionais.") }
        }
        if type == "shell", (a["command"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { throw UIError(message: "\(location): informe o comando.") }
        if type == "wheelModeCycle", modes.isEmpty { throw UIError(message: "Adicione um modo de rodinha antes de usar Alternar modos.") }
    }
    func save() {
        do {
            guard !baseline.isEmpty else { throw UIError(message:"Recarregue uma configuração válida antes de salvar.") }
            for (id, a) in buttons { try validate(a,id) }
            for (i,m) in modes.enumerated() {
                guard !(m["name"] as? String ?? "").trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else { throw UIError(message: "Dê um nome ao modo \(i+1).") }
                for direction in ["cw","ccw"] { try validate(m[direction] as? [String:Any] ?? [:], "Modo \(i+1)") }
            }
            let data = try JSONSerialization.data(withJSONObject:document,options:[.prettyPrinted,.sortedKeys,.withoutEscapingSlashes])
            _ = try JSONDecoder().decode(Config.self,from:data)
            guard try Data(contentsOf:url) == baseline else { throw UIError(message:"O arquivo mudou fora deste aplicativo. Recarregue antes de salvar para preservar essas mudanças.") }
            let backups = url.deletingLastPathComponent().appendingPathComponent("backups")
            try FileManager.default.createDirectory(at:backups,withIntermediateDirectories:true)
            try baseline.write(to:backups.appendingPathComponent("config-\(UUID().uuidString).json"),options:.atomic)
            try data.write(to:url,options:.atomic)
            baseline = data; dirty = false; message = "Salvo • o driver aplica em até 2 segundos"; error = nil
        } catch { self.error = error.localizedDescription }
    }
}

func actionTitle(_ a: [String:Any]) -> String {
    switch a["type"] as? String {
    case "keystroke": return (a["keystroke"] as? String ?? "Escolher atalho").replacingOccurrences(of:"shift+",with:"⇧").replacingOccurrences(of:"cmd+",with:"⌘").replacingOccurrences(of:"ctrl+",with:"⌃").replacingOccurrences(of:"opt+",with:"⌥").replacingOccurrences(of:"space",with:"Espaço").uppercased()
    case "wheelModeCycle": return "Alternar modos"
    case "mediaKey": return a["key"] as? String ?? "Multimídia"
    case "shell": return "Comando"
    case "battery": return "Bateria"
    default: return "Sem ação"
    }
}
