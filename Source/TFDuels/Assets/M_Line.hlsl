// The glowing yellow lines on the floor.
//MAIN
FSurfaceOutput MainPS(FSurfaceInput In)
{
    FSurfaceOutput Out = DefaultSurfaceOutput(In);
    Out.Emissive = LineColor.rgb * Brightness;
    return Out;
}
