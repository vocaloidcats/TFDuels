// Vampire duel: whatever health you take from an opponent is added to your own.
// Runs on the server, once per hit, with the health the victim really lost. The last hit on
// somebody with 5 health left gives 5, not the weapon's full damage.
namespace TFDuelsVampire
{
    // Health gained per point of damage. 1.0 = all of it.
    const float64 StealShare = 1.0;

    //@HookPostfix(UHealthComponent::OnTakeDamageEvent_Server)
    void AfterTakeDamage(UHealthComponent __instance, const FDiscoveryDamageTakenData&inout DamageTaken)
    {
        ADiscoveryCharacter Victim = Cast<ADiscoveryCharacter>(__instance.GetOwner());
        if (Victim == nullptr || !Victim.GetWorld().GetPathName().StartsWith("/TFDuels/"))
            return;

        // No attacker (falling), hurting yourself and hurting a teammate give nothing.
        AController Attacker = InstigatorUtilities::GetController(DamageTaken.InstigatorData);
        if (Attacker == nullptr || !TeamUtilities::IsEnemyOf(Victim, DamageTaken.InstigatorData.TeamId))
            return;
        APawn AttackerPawn = Attacker.GetControlledPawn();
        if (AttackerPawn == nullptr || AttackerPawn == Victim || !Health::IsAlive(AttackerPawn))
            return;
        if ((TFDuelsMods::ModsOf(Attacker) & TFDuelsMods::NoHealing) != 0)
            return;
        UHealthComponent AttackerHealth = UHealthComponent::Get(AttackerPawn, NAME_None);
        if (AttackerHealth == nullptr)
            return;

        float64 Missing = float64(AttackerHealth.GetMaxHealth()) - float64(AttackerHealth.GetHealth());
        float64 Gain = FMath::Min(float64(DamageTaken.GetActualDamage()) * StealShare, Missing);
        if (Gain <= 0.0)
            return;

        FIncomingHealing Healing;
        Healing.Amount = Gain;
        Healing.Instigator = DamageTaken.InstigatorData;
        AttackerHealth.ApplyHealing(Healing);
    }
}
