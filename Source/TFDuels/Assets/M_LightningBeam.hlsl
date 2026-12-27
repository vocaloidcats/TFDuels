// The beam: a steady core with three bolts dancing around it. It ends exactly at both ends.
float Hash11(float x)
{
    return frac(sin(x * 127.1) * 43758.5453);
}

float Wander(float x)
{
    float i = floor(x);
    float f = x - i;
    f = f * f * (3.0 - 2.0 * f);
    return lerp(Hash11(i), Hash11(i + 1.0), f) * 2.0 - 1.0;
}

//MAIN
FSurfaceOutput MainPS(FSurfaceInput In)
{
    FSurfaceOutput Out = DefaultSurfaceOutput(In);
    // Reach is the beam's length in centimetres, set by the script.
    float Along = In.UV0.x * Reach;
    // The player's own beam starts right before their eyes, so it starts out thinner by Slim.
    float Side = (In.UV0.y * 2.0 - 1.0) / lerp(1.0 - Slim, 1.0, saturate(Along / 300.0));
    float Beat = fmod(floor(View_GameTime * 32.0), 512.0);
    float Ends = smoothstep(0.0, 60.0, Along) * smoothstep(0.0, 40.0, Reach - Along);
    float Core = exp(-Side * Side * 260.0);
    float Glow = exp(-Side * Side * 14.0) * 0.16;
    for (int i = 0; i < 3; i++)
    {
        float Seed = Beat * 17.31 + float(i) * 91.7;
        float Path = Wander(Along * 0.035 + Seed) * 0.5 + Wander(Along * 0.13 + Seed * 1.7) * 0.22;
        float Off = Side - Path * Ends;
        Core += exp(-Off * Off * 900.0) * 0.8;
        Glow += exp(-Off * Off * 60.0) * 0.22;
    }
    float Edge = saturate((1.0 - Side * Side) * 3.0);
    Out.Emissive = (BeamColor.rgb * (Core + Glow) + float3(0.55, 0.75, 0.9) * Core * 0.6) * Brightness * Edge;
    Out.Opacity = 1.0;
    return Out;
}
