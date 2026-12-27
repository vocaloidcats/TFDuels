// Round modifiers: what they are called, which ones a round gets, and what they do to the players.
// A choice of modifiers is one number: bit 0 is the first one, and so on.
// Everything but the names and notes runs on the server. Launches, gravity, speed and jump height
// go through the same calls as the game's own jump pads and gravity zones, so players' games follow.

namespace TFDuelsMods
{
    const int32 Count = 12;
    const int32 All = 4095;
    // The first six are three pairs that contradict each other, one after the other.
    const int32 Pairs = 6;

    const int32 Close = 1;
    const int32 Long = 2;
    const int32 Sky = 4;
    const int32 Turns = 8;
    const int32 Tough = 16;
    const int32 Fragile = 32;
    const int32 Fast = 64;
    const int32 Floaty = 128;
    const int32 Jumpy = 256;
    const int32 Knock = 512;
    const int32 Heads = 1024;
    const int32 NoHealing = 2048;

    const FString Names = "CLOSE RANGE|LONG RANGE|SKY FIGHT|TAKE TURNS FLYING|500 HEALTH|100 HEALTH|SPEED BOOST|LOW GRAVITY|SUPER JUMP|KNOCKBACK|HEADSHOTS ONLY|NO HEALING";
    const FString Notes = "Stay inside the small square.|Stay on your side, at least 20 m apart.|Every time you land, you are launched again.|One flies, the other stays down. Then you swap.|Whatever class you are.|Whatever class you are.|You both run 40% faster.|Jumps and falls are slow.|Jumps are more than three times as high.|Hits push you back. Mind the edge.|Everything else does nothing.|Damage you deal does not heal you.";

    // How many modifiers one round can have.
    const int32 MostAtOnce = 1;
    // How often a round gets a modifier: with some that both picked, and with only one-sided picks.
    const float64 SharedShare = 0.2;
    const float64 OneSidedShare = 0.1;

    // Half the side of the square of CLOSE RANGE, and how far from the middle LONG RANGE starts.
    const float64 CloseHalf = 600.0;
    const float64 LongFrom = 1000.0;

    FString NameOf(int32 Mod)
    {
        TArray<FString> Parts;
        Names.ParseIntoArray(Parts, "|", true);
        return Parts[Mod];
    }

    FString NoteOf(int32 Mod)
    {
        TArray<FString> Parts;
        Notes.ParseIntoArray(Parts, "|", true);
        return Parts[Mod];
    }

    bool Has(int32 Mods, int32 Mod)
    {
        return (Mods & (1 << Mod)) != 0;
    }

    int32 CountOf(int32 Mods)
    {
        int32 Found = 0;
        for (int32 Mod = 0; Mod < Count; Mod++)
        {
            if (Has(Mods, Mod))
                Found++;
        }
        return Found;
    }

    // Those that contradict one of these.
    bool Clashes(int32 Mods, int32 Mod)
    {
        return Mod < Pairs && Has(Mods, Mod ^ 1);
    }

    // The modifiers in this number in random order.
    TArray<int32> Shuffled(int32 Mods)
    {
        TArray<int32> Order;
        for (int32 Mod = 0; Mod < Count; Mod++)
        {
            if (Has(Mods, Mod))
                Order.Insert(Mod, FMath::RandRange(0, Order.Num()));
        }
        return Order;
    }

    // Some modifiers at random, for the menu's button.
    int32 Surprise()
    {
        int32 Mods = 0;
        int32 Wanted = FMath::RandRange(2, 4);
        for (int32 Mod : Shuffled(All))
        {
            if (CountOf(Mods) < Wanted && !Clashes(Mods, Mod))
                Mods = Mods | (1 << Mod);
        }
        return Mods;
    }

    // One modifier at most, and most rounds have none. If there are some that both picked it is a
    // random one of those, otherwise, less often, a random one that only one of them picked. What
    // nobody picked never comes. Practice against the bot always gets one.
    int32 Choose(int32 One, int32 Two, bool bAlways)
    {
        int32 From = (One & Two) != 0 ? (One & Two) : (One | Two);
        if (From == 0 || (!bAlways && !TFDuelsCore::Chance((One & Two) != 0 ? SharedShare : OneSidedShare)))
            return 0;
        return 1 << Shuffled(From)[0];
    }

    // At the start of a round, once both have their guns.
    void Begin(int32 A, int32 B, int32 One, int32 Two, bool bAlways)
    {
        int32 Allowed = All;
        // The CL-40's grenades never hit a head.
        if (TFDuelsGuns::IndexOf(TFDuelsCore::State().Fighters[A].Gear.Gun.Get()) == 9 || TFDuelsGuns::IndexOf(TFDuelsCore::State().Fighters[B].Gear.Gun.Get()) == 9)
            Allowed = All - Heads;
        // The lightning gun makes no difference between head and body, and does not reach across.
        if (TFDuelsGuns::IndexOf(TFDuelsCore::State().Fighters[A].Gear.Gun.Get()) == TFDuelsGuns::Lightning || TFDuelsGuns::IndexOf(TFDuelsCore::State().Fighters[B].Gear.Gun.Get()) == TFDuelsGuns::Lightning)
            Allowed = Allowed & ~(Heads | Long);
        int32 Mods = Choose(One & Allowed, Two & Allowed, bAlways);
        for (int32 Which = 0; Which < 2; Which++)
        {
            FTFDuelsFighter& Fighter = TFDuelsCore::State().Fighters[Which == 0 ? A : B];
            Fighter.Mods = Mods;
            Fighter.Rounds++;
            Fighter.bTurn = Which == 0;
            Fighter.bUp = false;
            Fighter.NextLaunch = 0.0;
            Fighter.NextPush = 0.0;
        }
        if (Mods == 0)
            return;
        FString Line = "[TFDuels] Modifiers:";
        for (int32 Mod = 0; Mod < Count; Mod++)
        {
            if (Has(Mods, Mod))
                Line += " " + NameOf(Mod) + ",";
        }
        Log(Line);
    }

    // For the player's own game: round, modifiers, arena, side.
    FString RulesOf(const FTFDuelsFighter&in Fighter)
    {
        FString Text;
        Text.Append(Fighter.Rounds);
        TFDuelsBoard::AddCell(Text, Fighter.Mods);
        TFDuelsBoard::AddCell(Text, Fighter.Arena);
        TFDuelsBoard::AddCell(Text, Fighter.Side);
        return Text;
    }

    // Half the distance between the two at the start, or 0 for the usual one.
    float64 StartDistance(int32 Mods)
    {
        return (Mods & Close) != 0 ? 400.0 : ((Mods & Long) != 0 ? 1700.0 : 0.0);
    }

    // ---- Every tick for everybody who is alive ----

    void Keep(ADiscoveryCharacter Body, const FName&in Name, float64 Value)
    {
        float64 Now = float64(Body.AbilitySystem.GetAttributeBaseValue(UDiscoveryCharacterAttributeSet, Name, 0.0f));
        if (FMath::Abs(Now - Value) <= 0.001 * FMath::Max(1.0, Value))
            return;
        Body.AbilitySystem.TrySetAttributeBaseValue(UDiscoveryCharacterAttributeSet, Name, float32(Value));
        Body.AbilitySystem.SetReplicationKeyDirty();
    }

    // Health, speed, gravity and jumps. The game may use the same body again for the next round, so
    // this also puts everything back to normal.
    void Tune(int32 Index, ADiscoveryCharacter Body)
    {
        FTFDuelsFighter& Fighter = TFDuelsCore::State().Fighters[Index];
        const UCharacterArchetypeDataAsset Class = Body.GetArchetype();
        if (Class == nullptr)
            return;
        AController Controller = Fighter.Controller.Get();
        bool bBot = TFDuelsCore::PlayerOf(Controller).IsABot();
        float64 Health = float64(Body.HealthComponent.GetDefaultMaxHealth()) * float64(Class.BaseHealthMultiplier);
        // Bots start with the same health whatever their class is.
        if (bBot)
            Health *= TFDuelsSets::HealthFactor(Controller);
        if ((Fighter.Mods & Tough) != 0)
            Health = 500.0;
        else if ((Fighter.Mods & Fragile) != 0)
            Health = 100.0;
        if (FMath::Abs(float64(Body.HealthComponent.GetMaxHealth()) - Health) > 0.5)
        {
            Body.HealthComponent.SetNewMaxHealth(Health);
            Body.HealthComponent.SetHealth(Health);
        }
        UDiscoveryMovementSettingsDataAsset Normal = Class.GetMovementSettings();
        if (Normal == nullptr)
            return;
        Keep(Body, UDiscoveryCharacterAttributeSet::SpeedModifierName, (Fighter.Mods & Fast) != 0 ? 1.4 : 1.0);
        Keep(Body, UDiscoveryCharacterAttributeSet::GravityScaleName, Normal.GravityScale * ((Fighter.Mods & Floaty) != 0 ? 0.4 : 1.0));
        Keep(Body, UDiscoveryCharacterAttributeSet::JumpVelocityName, Normal.JumpVelocity * ((Fighter.Mods & Jumpy) != 0 ? 1.9 : 1.0));
    }

    bool IsOnGround(const ADiscoveryCharacter Body)
    {
        return Body.CharacterMovement.MovementMode == EMovementMode::MOVE_Walking;
    }

    // From here to where this player has to be, seen from the middle of the arena. Zero if they are
    // where they should be. Room: turn back this far before the line.
    FVector Inward(int32 Mods, int32 Side, const FVector&in Off, float64 Room)
    {
        FVector Way = FVector::ZeroVector;
        if ((Mods & Close) != 0)
        {
            float64 Half = CloseHalf - Room;
            Way.X = FMath::Clamp(Off.X, -Half, Half) - Off.X;
            Way.Y = FMath::Clamp(Off.Y, -Half, Half) - Off.Y;
        }
        else if ((Mods & Long) != 0)
        {
            float64 Sign = Side == 0 ? -1.0 : 1.0;
            Way.X = Sign * FMath::Max(0.0, LongFrom + Room - Off.X * Sign);
        }
        return Way;
    }

    void Throw(ADiscoveryCharacter Body, const FVector&in Speed, bool bWhole)
    {
        Body.LaunchCharacter(Speed, bWhole, bWhole);
        FGameplayEffectContextHandle Context;
        GASUtils::ApplyGameplayEffectToActor(Body, ULaunchCharacterGameplayEffect, 0.0, Context);
    }

    // Up in an arc that comes down somewhere else in the part of the arena they have to be in.
    void Launch(int32 Index, ADiscoveryCharacter Body, const FVector&in Off)
    {
        FTFDuelsFighter& Fighter = TFDuelsCore::State().Fighters[Index];
        FVector Goal(FMath::RandRange(-1300.0, 1300.0), FMath::RandRange(-1300.0, 1300.0), 0.0);
        if ((Fighter.Mods & Close) != 0)
            Goal = Goal * 0.35;
        else if ((Fighter.Mods & Long) != 0)
            Goal.X = (Fighter.Side == 0 ? -1.0 : 1.0) * FMath::RandRange(1150.0, 1600.0);
        // Gravity already includes LOW GRAVITY. The arcs differ, so they cannot be learned.
        float64 Gravity = FMath::Max(100.0, FMath::Abs(float64(Body.CharacterMovement.GetGravityZ())));
        float64 Flight = FMath::RandRange(1.4, 2.0) * ((Fighter.Mods & Floaty) != 0 ? 1.5 : 1.0);
        FVector Across = (Goal - Off) / Flight;
        Across.Z = 0.0;
        // Above 12 m/s the air slows players down.
        if (Across.Size() > 1100.0)
            Across = Across.GetSafeNormal() * 1100.0;
        Throw(Body, FVector(Across.X, Across.Y, Gravity * Flight * 0.5), true);
        Fighter.NextLaunch = Gameplay::GetTimeSeconds() + 0.3;
    }

    // Launches and lines. Only while the round counts.
    void Move(int32 Index, ADiscoveryCharacter Body)
    {
        FTFDuelsFighter& Fighter = TFDuelsCore::State().Fighters[Index];
        if ((Fighter.Mods & (Close | Long | Sky | Turns)) == 0 || !TFDuelsCore::IsLive(Index))
            return;
        float64 Now = Gameplay::GetTimeSeconds();
        FVector Off = Body.GetActorLocation() - TFDuelsCore::ArenaCenter(Fighter.Arena);
        bool bGround = IsOnGround(Body);
        if (bGround && Now >= Fighter.NextLaunch)
        {
            if ((Fighter.Mods & Sky) != 0)
            {
                Launch(Index, Body, Off);
                return;
            }
            if ((Fighter.Mods & Turns) != 0 && Fighter.bTurn)
            {
                if (!Fighter.bUp)
                {
                    Fighter.bUp = true;
                    Launch(Index, Body, Off);
                    return;
                }
                // Back down: the other one's turn.
                int32 Other = TFDuelsCore::OpponentOf(Index);
                Fighter.bUp = false;
                if (Other >= 0)
                {
                    Fighter.bTurn = false;
                    TFDuelsCore::State().Fighters[Other].bTurn = true;
                    TFDuelsCore::State().Fighters[Other].bUp = false;
                }
            }
        }
        // In the air only when far over the line, so a jump along it is fine.
        FVector Way = Inward(Fighter.Mods, Fighter.Side, Off, 0.0);
        float64 Over = Way.Size();
        if (Over < (bGround ? 1.0 : 250.0) || Now < Fighter.NextPush)
            return;
        Fighter.NextPush = Now + 0.35;
        FVector Speed = Way.GetSafeNormal() * FMath::Min(700.0 + Over * 1.5, 1800.0);
        Body.LaunchCharacter(FVector(Speed.X, Speed.Y, bGround ? 200.0 : 0.0), true, bGround);
    }

    void Update(int32 Index, ADiscoveryCharacter Body)
    {
        Tune(Index, Body);
        Move(Index, Body);
    }

    // ---- Hits ----

    int32 ModsOf(const AController Controller)
    {
        int32 Index = Controller == nullptr ? -1 : TFDuelsCore::IndexOf(Controller);
        return Index < 0 ? 0 : TFDuelsCore::State().Fighters[Index].Mods;
    }

    // Called for damage one fighter really did to the other.
    void AfterHit(int32 Attacker, APawn Victim, float64 Damage)
    {
        if ((TFDuelsCore::State().Fighters[Attacker].Mods & Knock) == 0)
            return;
        ADiscoveryCharacter Body = Cast<ADiscoveryCharacter>(Victim);
        APawn Shooter = TFDuelsCore::State().Fighters[Attacker].Controller.Get().GetControlledPawn();
        if (Body == nullptr || Shooter == nullptr || !Health::IsAlive(Body))
            return;
        FVector Way = Body.GetActorLocation() - Shooter.GetActorLocation();
        Way.Z = 0.0;
        // Automatic guns push a little many times, a sniper once and off the feet.
        FVector Speed = Way.GetSafeNormal() * FMath::Min(Damage * 8.0, 1000.0);
        Speed.Z = Damage >= 60.0 ? 250.0 : 0.0;
        Body.LaunchCharacter(Speed, false, false);
    }
}

// The lines on the floor of CLOSE RANGE and LONG RANGE. Only on the player's own computer.
namespace TFDuelsLines
{
    void AddLine(TArray<AStaticMeshActor>&inout Lines, const FVector&in Middle, float64 LengthX, float64 LengthY)
    {
        UStaticMesh Mesh = Cast<UStaticMesh>(FSoftObjectPath("/TFDuels/Meshes/SM_Line.SM_Line").TryLoad());
        if (Mesh == nullptr)
            return;
        AStaticMeshActor Line = SpawnActor(AStaticMeshActor, Middle, FRotator::ZeroRotator);
        if (Line == nullptr)
            return;
        Line.StaticMeshComponent.SetMobility(EComponentMobility::Movable);
        Line.StaticMeshComponent.SetStaticMesh(Mesh);
        Line.StaticMeshComponent.SetCollisionEnabled(ECollisionEnabled::NoCollision);
        Line.StaticMeshComponent.SetCastShadow(false);
        // The mesh is a square metre.
        Line.SetActorScale3D(FVector(LengthX * 0.01, LengthY * 0.01, 1.0));
        Lines.Add(Line);
    }

    void Show(TArray<AStaticMeshActor>&inout Lines, int32 Mods, int32 Arena)
    {
        for (AStaticMeshActor Line : Lines)
        {
            if (System::IsValid(Line))
                Line.DestroyActor();
        }
        Lines.Empty();
        FVector Middle = TFDuelsCore::ArenaCenter(Arena) + FVector(0.0, 0.0, 2.0);
        for (int32 Side = 0; Side < 2; Side++)
        {
            float64 Sign = Side == 0 ? -1.0 : 1.0;
            if ((Mods & TFDuelsMods::Close) != 0)
            {
                AddLine(Lines, Middle + FVector(Sign * TFDuelsMods::CloseHalf, 0.0, 0.0), 20.0, TFDuelsMods::CloseHalf * 2.0 + 20.0);
                AddLine(Lines, Middle + FVector(0.0, Sign * TFDuelsMods::CloseHalf, 0.0), TFDuelsMods::CloseHalf * 2.0 + 20.0, 20.0);
            }
            else if ((Mods & TFDuelsMods::Long) != 0)
                AddLine(Lines, Middle + FVector(Sign * TFDuelsMods::LongFrom, 0.0, 0.0), 20.0, 4000.0);
        }
    }
}
