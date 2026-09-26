using System;
using System.Text.Json;
using OpenTabletDriver.Plugin.Attributes;
using OpenTabletDriver.Plugin.Output;
using OpenTabletDriver.Plugin.Tablet;

namespace XPPenTools;

// Remaps pen pressure through a curve, the way the XP-Pen driver panel used to.
// Sits in the driver, so every app gets the same feel — not just one editor.
[PluginName("Pen: Pressure Curve")]
public sealed class PressureCurve : IPositionedPipelineElement<IDeviceReport>
{
    // XP-Pen Artist Ultra 16, from the tablet configuration OpenTabletDriver ships.
    private const float FullScale = 16383f;
    private const int Resolution = 1024;

    private float[] table;
    private string json = "[[0,0],[1,1]]";

    [Property("Curve points JSON")]
    public string CurveJson
    {
        get => json;
        set
        {
            var points = JsonSerializer.Deserialize<float[][]>(value)
                ?? throw new ArgumentException("Expected a list of [input, output] points.");
            table = Build(points);
            json = value;
        }
    }

    public PipelinePosition Position => PipelinePosition.PreTransform;
    public event Action<IDeviceReport> Emit;

    public void Consume(IDeviceReport report)
    {
        if (table != null && report is ITabletReport pen)
        {
            float input = Math.Clamp(pen.Pressure / FullScale, 0f, 1f);
            int index = (int)MathF.Round(input * (Resolution - 1));
            pen.Pressure = (uint)MathF.Round(table[index] * FullScale);
        }
        Emit?.Invoke(report);
    }

    // A plain cubic spline through hand-placed points overshoots: ask for a hard
    // ramp and it dips below the previous point on the way, so pressing harder
    // briefly writes lighter. Fritsch-Carlson limits the tangents so the curve can
    // only ever move the way the points move.
    internal static float[] Build(float[][] points)
    {
        if (points.Length < 2) throw new ArgumentException("A curve needs at least two points.");
        int n = points.Length;
        var x = new float[n];
        var y = new float[n];
        for (int i = 0; i < n; i++)
        {
            if (points[i].Length != 2) throw new ArgumentException("Each point is [input, output].");
            x[i] = points[i][0];
            y[i] = points[i][1];
            if (x[i] < 0f || x[i] > 1f || y[i] < 0f || y[i] > 1f)
                throw new ArgumentException("Points must stay between 0 and 1.");
            if (i > 0 && x[i] <= x[i - 1]) throw new ArgumentException("Inputs must increase.");
        }
        if (MathF.Abs(x[0]) > 1e-6f || MathF.Abs(x[n - 1] - 1f) > 1e-6f)
            throw new ArgumentException("The curve must start at input 0 and end at input 1.");

        var slope = new float[n - 1];
        for (int i = 0; i < n - 1; i++) slope[i] = (y[i + 1] - y[i]) / (x[i + 1] - x[i]);

        var tangent = new float[n];
        tangent[0] = slope[0];
        tangent[n - 1] = slope[n - 2];
        for (int i = 1; i < n - 1; i++) tangent[i] = (slope[i - 1] + slope[i]) / 2f;

        for (int i = 0; i < n - 1; i++)
        {
            if (slope[i] == 0f) { tangent[i] = 0f; tangent[i + 1] = 0f; continue; }
            float a = tangent[i] / slope[i], b = tangent[i + 1] / slope[i];
            float sum = a * a + b * b;
            if (sum > 9f)
            {
                float scale = 3f / MathF.Sqrt(sum);
                tangent[i] = scale * a * slope[i];
                tangent[i + 1] = scale * b * slope[i];
            }
        }

        var built = new float[Resolution];
        int segment = 0;
        for (int step = 0; step < Resolution; step++)
        {
            float t = step / (float)(Resolution - 1);
            while (segment < n - 2 && t > x[segment + 1]) segment++;
            float h = x[segment + 1] - x[segment];
            float s = (t - x[segment]) / h;
            float s2 = s * s, s3 = s2 * s;
            float value = (2f * s3 - 3f * s2 + 1f) * y[segment]
                        + (s3 - 2f * s2 + s) * h * tangent[segment]
                        + (-2f * s3 + 3f * s2) * y[segment + 1]
                        + (s3 - s2) * h * tangent[segment + 1];
            built[step] = Math.Clamp(value, 0f, 1f);
        }
        return built;
    }
}
