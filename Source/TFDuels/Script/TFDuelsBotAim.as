// The practice bot's shooting. Its player sets how many of its bullets hit.
class UTFDuelsBotAimState : UObject
{
    // Set while a changed shot is passed on, so it is not changed twice.
    bool bPassing = false;
}

namespace TFDuelsBotAim
{
    // Time to react after the duel starts to count.
    const float64 Reaction = 0.35;

    // Works the trigger. True while the bot wants to shoot.
    bool Shoot(AAIBotController Bot, ADiscoveryCharacter Body, APawn Target, int32 Fighter, int32 Accuracy)
    {
        float64 LiveAt = TFDuelsCore::LiveAtOf(Fighter);
        float64 Now = Gameplay::GetTimeSeconds();
        bool bWants = Accuracy > 0 && LiveAt >= 0.0 && Now >= LiveAt + Reaction && Health::IsAlive(Target);
        int32 Gun = TFDuelsGuns::IndexOf(TFDuelsCore::State().Fighters[Fighter].Gear.Gun.Get());
        bool bHeld = bWants;
        // Automatic guns fire in long bursts, for all others the trigger is pulled again and again.
        if (Gun >= 0 && TFDuelsGuns::Parts(Gun)[2] == "A")
            bHeld = bWants && Now - FMath::FloorToFloat(Now / 1.6) * 1.6 < 1.3;
        else
            bHeld = bWants && Now - FMath::FloorToFloat(Now / 0.2) * 0.2 < 0.1;
        UInputAbilityHelperComponent Input = UInputAbilityHelperComponent::Get(Body, NAME_None);
        if (Input != nullptr && Input.IsInputActionPressed(DiscoveryInputNames::PrimaryFire) != bHeld)
            AIBotUtils::TriggerInputState_Server(Bot, DiscoveryInputNames::PrimaryFire, bHeld);
        return bWants;
    }

    // Decides for every bullet whether it hits, before anybody sees it: straight at where the
    // player will be, or clearly past them.
    //@HookPrefix(ABallisticSystem::RequestProjectileSpawn)
    bool BeforeRequestProjectileSpawn(ABallisticSystem __instance, const FBallisticSpawnRequestParams&inout SpawnRequest)
    {
        UTFDuelsBotAimState Aim = Cast<UTFDuelsBotAimState>(UTFDuelsBotAimState.GetDefaultObject());
        APawn Shooter = Cast<APawn>(SpawnRequest.InstigatorData.GetInstigator());
        if (Aim.bPassing || !System::IsServer() || Shooter == nullptr || SpawnRequest.ProjectileProperties == nullptr || !TFDuelsCore::IsHere(Shooter.GetWorld()))
            return true;
        if (!TFDuelsCore::IsTestBot(Shooter.GetController()))
            return true;
        int32 Index = TFDuelsCore::IndexOf(Shooter.GetController());
        int32 Opponent = Index < 0 ? -1 : TFDuelsCore::OpponentOf(Index);
        APawn Target = Opponent < 0 ? nullptr : TFDuelsCore::State().Fighters[Opponent].Controller.Get().GetControlledPawn();
        if (Target == nullptr)
            return true;
        float64 Share = float64(TFDuelsSets::SettingsFor(Shooter.GetController()).Accuracy) * 0.01;

        FBallisticSpawnRequestParams Changed = SpawnRequest;
        FVector From = Changed.OriginAndDirections.Origin;
        float64 Speed = FMath::Max(1000.0, float64(Changed.ProjectileProperties.Velocity));
        float64 Flight = (Target.GetActorLocation() - From).Size() / Speed;
        FVector Point = Target.GetActorLocation() + Target.GetVelocity() * Flight;
        // Bullets fall on the way.
        Point.Z += 490.0 * float64(Changed.ProjectileProperties.GravityMultiplier) * Flight * Flight;
        // Where the head is, if nothing else counts.
        ADiscoveryCharacter Body = Cast<ADiscoveryCharacter>(Target);
        bool bHeads = Body != nullptr && (TFDuelsCore::State().Fighters[Index].Mods & TFDuelsMods::Heads) != 0;
        float64 Head = bHeads ? Body.Mesh.GetSocketLocation(n"Head").Z - Target.GetActorLocation().Z : 0.0;
        FVector Forward = (Point - From).GetSafeNormal();
        FVector Right = FVector(-Forward.Y, Forward.X, 0.0).GetSafeNormal();
        for (int32 Bullet = 0; Bullet < Changed.OriginAndDirections.Directions.Num(); Bullet++)
        {
            FVector End = Point;
            if (TFDuelsCore::Chance(Share))
                End.Z += bHeads ? Head + 5.0 : FMath::RandRange(-15.0, 45.0);
            else
            {
                End += Right * (FMath::RandRange(110.0, 220.0) * (TFDuelsCore::Chance(0.5) ? 1.0 : -1.0));
                End.Z += FMath::RandRange(-40.0, 120.0);
            }
            Changed.OriginAndDirections.Directions[Bullet] = (End - From).GetSafeNormal();
        }
        if (Changed.OriginAndDirections.Directions.Num() > 0)
            Changed.OriginAndDirections.AimDirection = Changed.OriginAndDirections.Directions[0];
        Aim.bPassing = true;
        __instance.RequestProjectileSpawn(Changed);
        Aim.bPassing = false;
        return false;
    }
}
