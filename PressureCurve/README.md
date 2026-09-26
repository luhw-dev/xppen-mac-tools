# Pressure curve filter

An OpenTabletDriver filter that remaps pen pressure through a curve, the way the XP-Pen
driver panel used to. It runs inside the driver, so the curve applies in every app.

Edit the curve in **Controle XP-Pen → Caneta**; this folder is only the filter it drives.

## Build and install

```sh
sh PressureCurve/build.sh
launchctl kickstart -k gui/$(id -u)/local.xppen.otd-daemon
```

Needs the .NET 8 SDK and an installed OpenTabletDriver to compile against. Without sudo:

```sh
curl -fsSL https://dot.net/v1/dotnet-install.sh | sh -s -- --channel 8.0 --install-dir "$HOME/.dotnet"
```

The build drops `PressureCurve.dll` into
`~/Library/Application Support/OpenTabletDriver/Plugins/PressureCurve/`, which is all
OpenTabletDriver needs to find it. Set `OTD_APP` if OpenTabletDriver.app is somewhere
unusual.

## The curve

`Curve points JSON` is a list of `[input, output]` pairs, both between 0 and 1, starting
at input 0 and ending at input 1, with inputs strictly increasing. Anything else is
rejected by the property setter rather than silently ignored.

Interpolation is Fritsch-Carlson monotone cubic, so a steep section never dips on the way
up — see [docs/DRIVER.md](../docs/DRIVER.md#the-pressure-curve) for why that matters. The
result is baked into a 1024-entry table when the setting is applied, so the hot path is a
lookup.

Full scale is 16383, the Artist Ultra 16's reported maximum.

## Tests

```sh
dotnet run -c Release -p:OtdAssemblies="$OTD/Contents/MacOS" --project PressureCurve/tests/Tests.csproj
```

Prints the table the filter builds for a known curve, and checks the setter rejects a
single point, a repeated input, an output above 1, and a curve that does not span 0 to 1.
The printed values are the ones the Swift test suite asserts, which is what keeps the
app's drawing and the driver's behaviour identical.
