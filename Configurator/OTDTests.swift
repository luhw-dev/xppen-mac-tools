import Foundation

// Shaped like the real settings.json, including keys this app never touches.
func fixture() -> [String: Any] {
    [
        "Revision": "0.6.7",
        "LockUsableAreaDisplay": true,
        "Tools": [],
        "FutureSetting": 42,                       // an OTD version this app has not seen
        "Profiles": [[
            "Tablet": "XP-Pen Artist Ultra 16",
            "OutputMode": ["Path": "OpenTabletDriver.Desktop.Output.AbsoluteMode", "Settings": [], "Enable": true],
            "Filters": [
                ["Path": "LocalTabletFilters.EraserNoTilt", "Settings": [], "Enable": true],
                ["Path": "LocalTabletFilters.FullCalibration",
                 "Settings": [["Property": "CalibrationJson", "Value": "[[0.04,0.08,0.04,0.08]]"]],
                 "Enable": true]
            ],
            "AbsoluteModeSettings": [
                "Display": ["Width": 1920.0, "Height": 1080.0, "X": 2472.0, "Y": 1620.0, "Rotation": 0.0],
                "Tablet": ["Width": 345.005, "Height": 193.975, "X": 172.5025, "Y": 96.9875, "Rotation": 0.0],
                "EnableClipping": true, "EnableAreaLimiting": false, "LockAspectRatio": false
            ],
            "Bindings": [
                "TipActivationThreshold": 1.0,
                "TipButton": ["Path": "OpenTabletDriver.Desktop.Binding.AdaptiveBinding", "Settings": [], "Enable": true],
                "PenButtons": [
                    ["Path": "OpenTabletDriver.Desktop.Binding.AdaptiveBinding", "Settings": [], "Enable": true],
                    ["Path": "OpenTabletDriver.Desktop.Binding.AdaptiveBinding", "Settings": [], "Enable": true]
                ],
                "DisablePressure": false, "DisableTilt": false,
                "UnknownBindingKey": "keep me"
            ],
            "RelativeModeSettings": ["XSensitivity": 10.0]
        ]]
    ]
}

func reserialised(_ document: OTDDocument) -> OTDDocument {
    let data = try! JSONSerialization.data(withJSONObject: document.raw)
    let raw = try! JSONSerialization.jsonObject(with: data) as! [String: Any]
    return OTDDocument(raw: raw, tablet: "XP-Pen Artist Ultra 16")!
}

@main struct OTDChecks {
 static func main() {
  guard var d = OTDDocument(raw: fixture(), tablet: "XP-Pen Artist Ultra 16") else { fatalError("perfil não encontrado") }
  assert(OTDDocument(raw: fixture(), tablet: "Wacom One") == nil)

  // Areas are centred, not cornered.
  assert(d.displayArea == OTDArea(width: 1920, height: 1080, x: 2472, y: 1620, rotation: 0))
  assert(d.displayArea.left == 1512 && d.displayArea.top == 1080)
  assert(OTDArea.covering(width: 1920, height: 1080, left: 1512, top: 1080) == d.displayArea)
  assert(d.isAbsolute && d.enableClipping && !d.lockAspectRatio)
  assert(d.tipThreshold == 1.0 && d.penButtons.count == 2)

  // Editing one field leaves every other key, known or not, exactly as it was.
  let baseline = d
  d.setTabletArea(OTDArea.covering(width: 172.5, height: 97.0, left: 86.25, top: 48.5))
  d.setFlag(true, key: "LockAspectRatio")
  d.setBindingFlag(true, key: "DisableTilt")
  d.setTipThreshold(0.4)
  let round = reserialised(d)
  assert(round.raw["FutureSetting"] as? Int == 42)
  assert((round.profile["RelativeModeSettings"] as? [String: Any])?["XSensitivity"] as? Double == 10.0)
  assert((round.profile["Bindings"] as? [String: Any])?["UnknownBindingKey"] as? String == "keep me")
  assert(round.tabletArea.width == 172.5 && round.tabletArea.x == 172.5)
  assert(round.lockAspectRatio && round.disableTilt && round.tipThreshold == 0.4)
  assert(round.displayArea == baseline.displayArea)         // untouched area did not drift

  // A filter toggle moves Enable and nothing else.
  var toggled = baseline
  toggled.setFilterEnabled(false, path: "LocalTabletFilters.FullCalibration")
  let calibration = toggled.filters.first { $0.path == "LocalTabletFilters.FullCalibration" }!
  assert(!calibration.enabled && calibration.isCalibration)
  assert(calibration.settingsPayload == baseline.filters.first { $0.isCalibration }!.settingsPayload)
  try! OTDGuard.checkCalibrationSurvives(before: baseline, after: toggled)   // switching off is allowed

  // Losing the filter, or its stored points, is not.
  var wiped = baseline.raw
  var profiles = wiped["Profiles"] as! [[String: Any]]
  profiles[0]["Filters"] = [["Path": "LocalTabletFilters.EraserNoTilt", "Settings": [], "Enable": true]]
  wiped["Profiles"] = profiles
  let without = OTDDocument(raw: wiped, tablet: "XP-Pen Artist Ultra 16")!
  var threw = false
  do { try OTDGuard.checkCalibrationSurvives(before: baseline, after: without) } catch { threw = true }
  assert(threw, "remover a calibragem tinha de ser recusado")

  var emptied = baseline.raw
  profiles = emptied["Profiles"] as! [[String: Any]]
  var filters = profiles[0]["Filters"] as! [[String: Any]]
  filters[1]["Settings"] = [["Property": "CalibrationJson", "Value": ""]]
  profiles[0]["Filters"] = filters; emptied["Profiles"] = profiles
  threw = false
  do { try OTDGuard.checkCalibrationSurvives(before: baseline,
        after: OTDDocument(raw: emptied, tablet: "XP-Pen Artist Ultra 16")!) } catch { threw = true }
  assert(threw, "esvaziar os pontos tinha de ser recusado")

  // Bindings: replacing a path keeps the entry, clearing it empties the slot.
  var bound = baseline
  bound.setBinding(path: "OpenTabletDriver.Desktop.Binding.KeyBinding", at: "PenButtons", index: 1)
  assert(reserialised(bound).penButtons[1] == "OpenTabletDriver.Desktop.Binding.KeyBinding")
  assert(reserialised(bound).penButtons[0] == "OpenTabletDriver.Desktop.Binding.AdaptiveBinding")
  bound.setBinding(path: nil, at: "PenButtons", index: 0)
  assert(reserialised(bound).penButtons[0] == nil)
  bound.setOutputMode("OpenTabletDriver.Desktop.Output.RelativeMode")
  assert(!reserialised(bound).isAbsolute)

  // Console output parsing.
  let listed = OTDParse.listing("""
  OpenTabletDriver.Desktop.Binding.KeyBinding [Key Binding]
  tilt_calibrate.TiltCalibration [Tilt calibration]
  rubbish without brackets
  """)
  assert(listed == [OTDParse.Listed(path: "OpenTabletDriver.Desktop.Binding.KeyBinding", name: "Key Binding"),
                    OTDParse.Listed(path: "tilt_calibrate.TiltCalibration", name: "Tilt calibration")])

  let screens = OTDParse.displays("""
  0: Display 0 (1512x982@<0, 859>)
  1: Display 1 (1920x1080@<1512, 0>)
  """)
  assert(screens.count == 2)
  assert(screens[1].index == 1 && screens[1].area == OTDArea.covering(width: 1920, height: 1080, left: 1512, top: 0))
  assert(OTDParse.displays("lixo").isEmpty)

  // Filter settings: added when missing, updated in place, and never clobbering
  // the sibling values stored alongside.
  var withCurve = baseline
  withCurve.ensureFilter(path: "XPPenTools.PressureCurve", defaults: ["Curve points JSON": "[[0,0],[1,1]]"])
  assert(withCurve.filters.contains { $0.path == "XPPenTools.PressureCurve" })
  assert(withCurve.filterSetting("XPPenTools.PressureCurve", property: "Curve points JSON") == "[[0,0],[1,1]]")
  let countBefore = withCurve.filters.count
  withCurve.ensureFilter(path: "XPPenTools.PressureCurve")          // already there
  assert(withCurve.filters.count == countBefore)
  withCurve.setFilterSetting("[[0,0],[0.3,0.55],[1,1]]", property: "Curve points JSON", path: "XPPenTools.PressureCurve")
  let reloaded = reserialised(withCurve)
  assert(reloaded.filterSetting("XPPenTools.PressureCurve", property: "Curve points JSON") == "[[0,0],[0.3,0.55],[1,1]]")
  assert(reloaded.filterSetting("LocalTabletFilters.FullCalibration", property: "CalibrationJson") == "[[0.04,0.08,0.04,0.08]]")
  try! OTDGuard.checkCalibrationSurvives(before: baseline, after: reloaded)
  assert(reloaded.filterSetting("XPPenTools.PressureCurve", property: "Ausente") == nil)

  // The curve the app draws has to be the curve the C# filter applies. These are
  // the values the plugin printed for the same points; they must not drift.
  let curve = try! PressureCurve.build([CGPoint(x: 0, y: 0), CGPoint(x: 0.3, y: 0.55),
                                        CGPoint(x: 0.7, y: 0.8), CGPoint(x: 1, y: 1)])
  assert(curve.count == 1024)
  let golden: [(Int, Float)] = [(0, 0), (1, 0.0017940326), (64, 0.120933756), (128, 0.24776947),
                                (256, 0.4796976), (307, 0.5501201), (512, 0.7043956),
                                (717, 0.8005683), (900, 0.9192421), (1022, 0.9993483), (1023, 1)]
  for (index, expected) in golden {
    assert(curve[index] == expected, "curva divergiu do plugin em \(index): \(curve[index]) != \(expected)")
  }
  // Monotone by construction: pressing harder never writes lighter.
  for i in 1..<curve.count { assert(curve[i] >= curve[i - 1], "curva desceu no índice \(i)") }

  let straight = try! PressureCurve.build(PressureCurve.identity)
  assert(straight[0] == 0 && straight[1023] == 1 && abs(straight[512] - 512.0 / 1023) < 1e-6)

  for bad in [[CGPoint(x: 0, y: 0)],
              [CGPoint(x: 0, y: 0), CGPoint(x: 0.3, y: 0.5), CGPoint(x: 0.3, y: 0.9), CGPoint(x: 1, y: 1)],
              [CGPoint(x: 0, y: 0), CGPoint(x: 0.5, y: 1.4), CGPoint(x: 1, y: 1)],
              [CGPoint(x: 0.2, y: 0), CGPoint(x: 1, y: 1)],
              [CGPoint(x: 0, y: 0), CGPoint(x: 0.5, y: 0.5)]] {
    var rejected = false
    do { _ = try PressureCurve.build(bad) } catch { rejected = true }
    assert(rejected, "a curva aceitou pontos inválidos: \(bad)")
  }

  // Round trip through the string the filter stores.
  let written = PressureCurve.json([CGPoint(x: 0, y: 0), CGPoint(x: 0.3, y: 0.55), CGPoint(x: 1, y: 1)])
  assert(written == "[[0,0],[0.3,0.55],[1,1]]", written)
  assert(PressureCurve.points(fromJSON: written)?.count == 3)
  assert(PressureCurve.points(fromJSON: "nonsense") == nil)
  assert(PressureCurve.points(fromJSON: "[[0,0]]") == nil)

  // Pen profiles carry only pen settings. The point of the whole design is that
  // switching pens cannot disturb the area mapping or the calibration.
  var penDoc = baseline
  penDoc.ensureFilter(path: PenProfiles.curveFilter,
                      defaults: [PenProfiles.curveProperty: PressureCurve.json(PressureCurve.identity)])
  let captured = PenProfiles.capture(from: penDoc, named: "X3 Pro")
  assert(captured.name == "X3 Pro" && captured.pressure && captured.tilt)
  assert(captured.tipThreshold == 1.0 && captured.penButtons.count == 2)
  assert(!captured.curveEnabled)

  var soft = captured
  soft.name = "Slim"
  soft.curve = "[[0,0],[0.4,0.7],[1,1]]"
  soft.curveEnabled = true
  soft.tipThreshold = 12
  soft.tilt = false
  soft.penButtons = ["OpenTabletDriver.Desktop.Binding.KeyBinding", nil]

  var target = penDoc
  PenProfiles.apply(soft, to: &target)
  let applied = reserialised(target)
  assert(applied.filterSetting(PenProfiles.curveFilter, property: PenProfiles.curveProperty) == "[[0,0],[0.4,0.7],[1,1]]")
  assert(applied.filters.first { $0.path == PenProfiles.curveFilter }?.enabled == true)
  assert(applied.tipThreshold == 12 && applied.disableTilt && !applied.disablePressure)
  assert(applied.penButtons[0] == "OpenTabletDriver.Desktop.Binding.KeyBinding")
  // A slot the profile leaves empty keeps whatever was bound there.
  assert(applied.penButtons[1] == "OpenTabletDriver.Desktop.Binding.AdaptiveBinding")
  // Untouched by design:
  assert(applied.displayArea == baseline.displayArea && applied.tabletArea == baseline.tabletArea)
  assert(applied.enableClipping == baseline.enableClipping)
  assert(applied.filterSetting("LocalTabletFilters.FullCalibration", property: "CalibrationJson")
         == "[[0.04,0.08,0.04,0.08]]")
  try! OTDGuard.checkCalibrationSurvives(before: baseline, after: applied)
  // Capturing what we applied gives the profile back, with the untouched slot filled in.
  var expected = soft
  expected.penButtons = ["OpenTabletDriver.Desktop.Binding.KeyBinding", "OpenTabletDriver.Desktop.Binding.AdaptiveBinding"]
  assert(PenProfiles.capture(from: applied, named: "Slim") == expected)

  // A profile carrying no bindings at all — a hand-written file, or one from an
  // older version — must never leave the pen tip bound to nothing.
  var bare = PenProfile(name: "Cru")
  bare.tipBinding = nil; bare.eraserBinding = nil; bare.penButtons = []
  var survivor = penDoc
  PenProfiles.apply(bare, to: &survivor)
  let afterBare = reserialised(survivor)
  assert(afterBare.tipBinding == baseline.tipBinding, "o perfil cru apagou o vínculo da ponta")
  assert(afterBare.penButtons == baseline.penButtons)

  // Cycling, which is what a remote key does.
  let two = [captured, soft]
  assert(PenProfiles.next(after: "X3 Pro", in: two)?.name == "Slim")
  assert(PenProfiles.next(after: "Slim", in: two)?.name == "X3 Pro")
  assert(PenProfiles.next(after: "desconhecido", in: two)?.name == "X3 Pro")
  assert(PenProfiles.next(after: nil, in: two)?.name == "X3 Pro")
  assert(PenProfiles.next(after: "X3 Pro", in: []) == nil)
  assert(PenProfiles.uniqueName("X3 Pro", in: two) == "X3 Pro 2")
  assert(PenProfiles.uniqueName("Novo", in: two) == "Novo")

  // The file round trips, and a missing or corrupt one is simply empty.
  let penURL = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString)/pens.json")
  try! PenProfiles.save(PenProfileFile(active: "Slim", profiles: two), to: penURL)
  assert(PenProfiles.load(from: penURL) == PenProfileFile(active: "Slim", profiles: two))
  try! Data("nao e json".utf8).write(to: penURL)
  assert(PenProfiles.load(from: penURL).profiles.isEmpty)
  assert(PenProfiles.load(from: penURL.appendingPathComponent("ausente")).profiles.isEmpty)

  print("PASS: OTD round trip, unknown keys, centred areas, calibration guard, bindings, console parsing")
  // The photo chosen for a model survives updating that model from the driver.
  var withArt = PenProfiles.capture(from: penDoc, named: "X3 Pro", artwork: "x3-pro")
  assert(withArt.artwork == "x3-pro")
  withArt = PenProfiles.capture(from: penDoc, named: withArt.name, artwork: withArt.artwork)
  assert(withArt.artwork == "x3-pro", "atualizar o modelo perdeu a imagem")
  assert(PenProfiles.capture(from: penDoc, named: "Sem foto").artwork == nil)

  let artURL = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString)/pens.json")
  try! PenProfiles.save(PenProfileFile(active: "X3 Pro", profiles: [withArt]), to: artURL)
  assert(PenProfiles.load(from: artURL).profiles.first?.artwork == "x3-pro")

  // Every hotspot has to sit on the pen, or it is a button floating in empty space.
  assert(PenArtwork.named("x3-pro") != nil && PenArtwork.named("x3-slim") != nil)
  assert(PenArtwork.named("inexistente") == nil && PenArtwork.named(nil) == nil)
  for art in PenArtwork.catalogue {
    let unit = CGRect(x: 0, y: 0, width: 1, height: 1)
    assert(unit.contains(art.content), "\(art.id): caixa do conteúdo fora da imagem")
    var spots = art.buttons + [art.tip]
    if let eraser = art.eraser { spots.append(eraser) }
    assert(spots.count >= 3, "\(art.id): poucos pontos clicáveis")
    for spot in spots {
      assert(unit.contains(spot), "\(art.id): ponto clicável fora da imagem: \(spot)")
      // Horizontally on the barrel, vertically within the pen's own extent.
      assert(spot.midX >= art.content.minX - 0.01 && spot.midX <= art.content.maxX + 0.01,
             "\(art.id): ponto clicável ao lado da caneta: \(spot)")
      assert(spot.minY >= art.content.minY - 0.02 && spot.maxY <= art.content.maxY + 0.02,
             "\(art.id): ponto clicável acima ou abaixo da caneta: \(spot)")
    }
    // The two buttons must not overlap, or one swallows the other's clicks.
    assert(!art.buttons[0].intersects(art.buttons[1]), "\(art.id): botões sobrepostos")
    assert(art.buttons[0].minY < art.buttons[1].minY, "\(art.id): botões fora de ordem")
    assert(art.tip.midY > art.buttons[1].maxY, "\(art.id): a ponta não está abaixo dos botões")
  }
  assert(PenArtwork.catalogue[0].part(at: 1) == "PenButtons.1")

  print("PASS: pen profiles carry only pen settings, cycle, and leave area and calibration alone")
  print("PASS: pen artwork keeps its photo across updates and every hotspot lands on the pen")
  print("PASS: pressure curve matches the driver filter, stays monotone, rejects bad points")
 }
}
