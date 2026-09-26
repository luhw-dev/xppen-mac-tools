using System;
using System.Text.Json;
using XPPenTools;

// Dumps the curve the plugin will apply, so the Swift editor can be checked
// against it byte for byte. Also covers the validation the setter performs.
var curve = new PressureCurve();
curve.CurveJson = "[[0,0],[0.3,0.55],[0.7,0.8],[1,1]]";

var table = PressureCurve.Build(JsonSerializer.Deserialize<float[][]>(curve.CurveJson));
foreach (var index in new[] { 0, 1, 64, 128, 256, 307, 512, 717, 900, 1022, 1023 })
    Console.WriteLine($"{index} {table[index]:R}");

void Rejects(string json, string why)
{
    try { new PressureCurve().CurveJson = json; throw new Exception($"accepted {why}"); }
    catch (ArgumentException) { }
}
Rejects("[[0,0]]", "a single point");
Rejects("[[0,0],[0.3,0.5],[0.3,0.9],[1,1]]", "a repeated input");
Rejects("[[0,0],[0.5,1.4],[1,1]]", "an output above 1");
Rejects("[[0.2,0],[1,1]]", "a curve not starting at 0");
Rejects("[[0,0],[0.5,0.5]]", "a curve not ending at 1");
Console.Error.WriteLine("PASS: C# curve rejects bad point sets");
