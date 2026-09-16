import Foundation
@main struct Checks {
 static func main() throws {
 let dir=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
 try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
 defer {try? FileManager.default.removeItem(at:dir)}
 let url=dir.appendingPathComponent("config.json")
 let original=Data(#"{"buttons":{"BTN_1":{"type":"keystroke","keystroke":"cmd+z","silent":true}},"wheelModes":[],"overlayCommand":"custom","futureSetting":42}"#.utf8)
 try original.write(to:url)
 let s=Store(url:url)
 assert(s.error == nil)
 var a=s.action("BTN_1");a["keystroke"]="shift+cmd+z";s.setAction("BTN_1",a);s.save()
 assert(!s.dirty && s.error == nil)
 let saved=try JSONSerialization.jsonObject(with:Data(contentsOf:url)) as! [String:Any]
 assert(saved["futureSetting"] as? Int == 42)
 assert(saved["overlayCommand"] as? String == "custom")
 assert(s.action("BTN_1")["silent"] as? Bool == true)
 let backupFiles = try FileManager.default.contentsOfDirectory(atPath:dir.appendingPathComponent("backups").path); assert(backupFiles.count == 1)
 a["keystroke"]="cmd+unsupported";s.setAction("BTN_1",a);let before=try Data(contentsOf:url);s.save();assert(s.error != nil);let afterInvalid = try Data(contentsOf:url); assert(afterInvalid == before)
 s.reload();a=s.action("BTN_1");a["keystroke"]="b";s.setAction("BTN_1",a)
 try original.write(to:url);s.save();assert(s.error != nil);let afterConflict = try Data(contentsOf:url); assert(afterConflict == original)
 s.reload();s.addMode();s.addMode()
 let removed=s.modeIDs[0], survivor=s.modeIDs[1]
 s.updateMode(survivor,field:"name",value:"Survivor")
 s.removeMode(removed)
 assert(s.mode(removed).isEmpty)
 s.updateMode(removed,field:"name",value:"Stale binding")
 assert(s.mode(survivor)["name"] as? String == "Survivor")
 s.removeMode(removed);s.moveModeUp(removed)
 s.addMode();let moved=s.modeIDs[1];s.moveModeUp(moved)
 assert(s.modeIDs.first == moved)
 s.updateMode(survivor,field:"name",value:"After reorder")
 assert(s.modes[1]["name"] as? String == "After reorder")
 for id in s.modeIDs {s.removeMode(id)}
 assert(s.modes.isEmpty && s.modeIDs.isEmpty)
 print("PASS: deleted bindings, stable identity after reorder, remove all modes")
 print("PASS: round trip, unknown fields, backup, invalid shortcut protection, external edit conflict")
 }
}
