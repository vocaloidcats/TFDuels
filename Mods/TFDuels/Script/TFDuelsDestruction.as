// This map has nothing breakable, so the game never builds a destruction graph for it.
// Both the server and the joining player wait for that graph, so tell each of them it is done.
namespace TFDuels
{
    bool IsTFDuels(const UWorld World)
    {
        return World != nullptr && World.GetPathName().StartsWith("/TFDuels/");
    }

    // Server: lets the player through setup.
    //@HookPostfix(ADiscoveryGameMode::OnMapSelectionApplied)
    void AfterMapSelectionApplied(ADiscoveryGameMode __instance, bool&inout ___bDestructionGraphBuilt)
    {
        if (___bDestructionGraphBuilt || !IsTFDuels(__instance.GetWorld()))
            return;
        ___bDestructionGraphBuilt = true;
        Log("[TFDuels] Nothing breakable on this map, skipping the destruction graph.");
    }

    // Player: lets the loading screen close.
    //@HookPostfix(DiscoveryInitializatonObjectUtils::IsPlayerDestructionInfoInitialized)
    void AfterIsPlayerDestructionInfoInitialized(const FEmbarkInitializationContext&inout InContext, bool&inout __result)
    {
        if (!__result && InContext.Controller != nullptr && IsTFDuels(InContext.Controller.GetWorld()))
            __result = true;
    }
}