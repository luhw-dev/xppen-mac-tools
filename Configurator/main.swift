import AppKit

// A remote key or a script can switch pen models without the window ever opening:
//     "Controle XP-Pen.app/Contents/MacOS/ACK05Configurator" --pen next
//     "…/ACK05Configurator" --pen "X3 Pro"
let arguments = Array(CommandLine.arguments.dropFirst())
if let flag = arguments.first, flag == "--pen" || flag == "--pen-profile" {
    exit(PenProfileCLI.run(Array(arguments.dropFirst())))
}
if arguments.first == "--list-pens" {
    let file = PenProfiles.load()
    for profile in file.profiles {
        print(profile.name == file.active ? "* \(profile.name)" : "  \(profile.name)")
    }
    exit(file.profiles.isEmpty ? 1 : 0)
}

// Applying a profile without opening the window, so a remote key can do it.
enum PenProfileCLI {
    static func run(_ arguments: [String]) -> Int32 {
        let file = PenProfiles.load()
        guard !file.profiles.isEmpty else {
            FileHandle.standardError.write(Data("Nenhum perfil de caneta salvo ainda.\n".utf8)); return 1
        }
        let wanted = arguments.first ?? "next"
        let profile = wanted == "next"
            ? PenProfiles.next(after: file.active, in: file.profiles)
            : file.profiles.first { $0.name.caseInsensitiveCompare(wanted) == .orderedSame }
        guard let profile else {
            FileHandle.standardError.write(Data("Perfil \"\(wanted)\" não existe. Disponíveis: \(file.profiles.map(\.name).joined(separator: ", "))\n".utf8))
            return 1
        }
        do {
            let baseline = try OTDClient.snapshot()
            var edited = baseline
            PenProfiles.apply(profile, to: &edited)
            try OTDClient.commit(edited, verifying: baseline)
            var updated = file
            updated.active = profile.name
            try PenProfiles.save(updated)
            print(profile.name)
            return 0
        } catch {
            FileHandle.standardError.write(Data("\(error.localizedDescription)\n".utf8))
            return 1
        }
    }
}

ConfiguratorApp.main()
