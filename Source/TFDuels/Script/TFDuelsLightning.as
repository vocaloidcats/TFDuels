// The lightning gun's beam and hum. The gun itself is an ordinary automatic gun with instant hits,
// so damage, hit checks and stats work like for every other gun. The game tells every player about
// every shot; here, on players' own computers only, those shots become one steady beam per shooter.
// Your own gun sits below the bottom middle of the screen with only its two prongs in view, and has no hands. Others hold theirs.

struct FTFDuelsBeam
{
    TWeakObjectPtr<APawn> Shooter;
    TWeakObjectPtr<AActor> Item;
    // Where the last shot went, and where the beam points now.
    FVector Wanted;
    FVector Shown;
    float64 LastShot = -10.0;
}

class UTFDuelsLightningState : UObject
{
    TArray<FTFDuelsBeam> Beams;
}

class ATFDuelsBeamActor : AActor
{
    UPROPERTY(DefaultComponent, RootComponent)
    USceneComponent Root;

    UPROPERTY(DefaultComponent, Attach = Root)
    UStaticMeshComponent Beam;
    default Beam.SetMobility(EComponentMobility::Movable);
    default Beam.SetCollisionEnabled(ECollisionEnabled::NoCollision);
    default Beam.SetCastShadow(false);

    // Lights up what the beam touches.
    UPROPERTY(DefaultComponent, Attach = Root)
    UPointLightComponent Spark;
    default Spark.SetMobility(EComponentMobility::Movable);
    default Spark.SetCastShadows(false);
    default Spark.SetLightColor(FLinearColor(0.3f, 0.65f, 1.0f));
    default Spark.SetAttenuationRadius(350.0f);
    default Spark.SetIntensity(2500.0f);

    UAudioComponent Hum;
    UMaterialInstanceDynamic Look;
    bool bOn = false;
}

// The gun on the player's own screen.
class ATFDuelsGunView : AActor
{
    UPROPERTY(DefaultComponent, RootComponent)
    USceneComponent Root;

    UPROPERTY(DefaultComponent, Attach = Root)
    UStaticMeshComponent Gun;
    default Gun.SetMobility(EComponentMobility::Movable);
    default Gun.SetCollisionEnabled(ECollisionEnabled::NoCollision);
    default Gun.SetCastShadow(false);
    default Gun.SetReceivesDecals(false);

    bool bOn = false;
}

namespace TFDuelsLightning
{
    const FName Gun(n"DA_Item_LightningGun");
    // Where the gun is, seen from the eyes, in centimetres, for the field of view it was placed with:
    // View is the height of half the screen at a distance of 1. Tilt is how far its nose points up.
    const float64 Ahead = 8.0;
    const float64 Below = 20.75;
    const float64 Tilt = 8.0;
    const float64 View = 0.67;
    // Between the tips of the prongs, seen from the gun.
    const float64 TipAhead = 21.0;
    const float64 TipAbove = 2.7;
    const FName Bullet(n"DA_ProjectileProperties_LightningGun");
    // The same as in make_lightning.py.
    const float64 Range = 2500.0;
    // Shots come every 0.05 s; a little longer than that, so that lost packets do not make it flicker.
    const float64 Hold = 0.14;

    //@HookPostfix(ABallisticSystem::RegisterProjectile)
    void AfterBeamShot(const FBallisticSpawnRequestParams&inout RequestParams)
    {
        if (System::IsDedicatedServer() || RequestParams.ProjectileProperties == nullptr || RequestParams.ProjectileProperties.GetName() != Bullet)
            return;
        APawn Shooter = Cast<APawn>(RequestParams.InstigatorData.GetInstigator());
        if (Shooter == nullptr || RequestParams.OriginAndDirections.Directions.Num() == 0)
            return;
        UTFDuelsLightningState State = UTFDuelsLightningState.GetDefaultObject();
        int32 Found = -1;
        for (int32 Index = State.Beams.Num() - 1; Index >= 0; Index--)
        {
            if (State.Beams[Index].Shooter.Get() == Shooter)
                Found = Index;
        }
        if (Found < 0)
        {
            FTFDuelsBeam Fresh;
            Fresh.Shooter = Shooter;
            State.Beams.Add(Fresh);
            Found = State.Beams.Num() - 1;
        }
        FTFDuelsBeam& Beam = State.Beams[Found];
        double Now = Gameplay::GetTimeSeconds();
        Beam.Item = RequestParams.InstigatorData.GetCauser();
        Beam.Wanted = RequestParams.OriginAndDirections.Directions[0];
        if (Now - Beam.LastShot > Hold || Now < Beam.LastShot)
            Beam.Shown = Beam.Wanted;
        Beam.LastShot = Now;
    }

    // Half the screen's height at a distance of 1, for whatever field of view is used right now.
    float64 HalfHeight()
    {
        APlayerController Local = Gameplay::GetPlayerController(0);
        if (Local == nullptr)
            return View;
        int32 Wide = 0;
        int32 High = 0;
        Local.GetViewportSize(Wide, High);
        FVector Place;
        FVector Middle;
        FVector Bottom;
        if (Wide <= 0 || High <= 0 || !Local.DeprojectScreenPositionToWorld(float32(Wide) * 0.5f, float32(High) * 0.5f, Place, Middle)
            || !Local.DeprojectScreenPositionToWorld(float32(Wide) * 0.5f, float32(High), Place, Bottom))
            return View;
        float64 Share = FMath::Clamp(Middle.DotProduct(Bottom), 0.2, 0.999);
        return FMath::Sqrt(1.0 - Share * Share) / Share;
    }

    bool Holds(ADiscoveryCharacter Character)
    {
        if (!System::IsValid(Character.InventoryComponent))
            return false;
        AItem Item = Character.InventoryComponent.GetEquippedItem();
        return System::IsValid(Item) && Item.ItemDataAsset != nullptr && Item.ItemDataAsset.GetName() == Gun;
    }

    // Where the beam starts.
    FVector StartOf(AActor Causer, const FVector&in Eyes, const FVector&in Along)
    {
        FVector Point = Eyes;
        AItem Item = Cast<AItem>(Causer);
        AItemStyleActor Style = Item == nullptr ? nullptr : Item.GetItemStyleActor();
        bool bStyle = System::IsValid(Style) && System::IsValid(Style.ItemStyle);
        if (bStyle)
            Point = Style.ItemStyle.GetSocketTransform(n"weapon_root", ERelativeTransformSpace::RTS_World).GetLocation() + Along * 38.0 + FVector(0.0, 0.0, 11.0);
        if (!bStyle || Point.Distance(Eyes) > 220.0)
            Point = Eyes + Along * 45.0 - Along.Rotation().GetUpVector() * 25.0;
        return Point;
    }
}

class UTFDuelsLightningSubsystem : UScriptWorldSubsystem
{
    UPROPERTY(Transient)
    private UStaticMesh BeamMesh;
    UPROPERTY(Transient)
    private UMaterialInterface BeamLook;
    UPROPERTY(Transient)
    private USoundBase HumSound;
    UPROPERTY(Transient)
    private TArray<ATFDuelsBeamActor> Actors;
    UPROPERTY(Transient)
    private UStaticMesh GunMesh;
    UPROPERTY(Transient)
    private ATFDuelsGunView GunView;
    // Who holds the gun on this screen, and so has no hands.
    UPROPERTY(Transient)
    private ADiscoveryCharacter Holder;
    private float64 GunStretch = 1.0;

    UFUNCTION(BlueprintOverride, NotBlueprintCallable)
    bool ShouldCreateSubsystem(UObject SubsystemOuter) const
    {
        UWorld World = Cast<UWorld>(SubsystemOuter);
        return World != nullptr && World.IsGameWorld() && World.GetNetMode() != ENetMode::NM_DedicatedServer;
    }

    UFUNCTION(BlueprintOverride, NotBlueprintCallable)
    void OnWorldBeginPlay()
    {
        UTFDuelsLightningState.GetDefaultObject().Beams.Empty();
    }

    private bool Load()
    {
        if (!System::IsValid(BeamMesh))
            BeamMesh = Cast<UStaticMesh>(FSoftObjectPath("/TFDuels/Lightning/SM_LightningBeam.SM_LightningBeam").TryLoad());
        if (!System::IsValid(BeamLook))
            BeamLook = Cast<UMaterialInterface>(FSoftObjectPath("/TFDuels/Lightning/M_LightningBeam.M_LightningBeam").TryLoad());
        if (!System::IsValid(HumSound))
            HumSound = Cast<USoundBase>(FSoftObjectPath("/TFDuels/Lightning/S_LightningHum.S_LightningHum").TryLoad());
        return System::IsValid(BeamMesh) && System::IsValid(BeamLook);
    }

    private ATFDuelsBeamActor ActorFor(int32 Index)
    {
        while (Actors.Num() <= Index)
            Actors.Add(nullptr);
        if (System::IsValid(Actors[Index]))
            return Actors[Index];
        ATFDuelsBeamActor Fresh = SpawnActor(ATFDuelsBeamActor, FVector::ZeroVector, FRotator::ZeroRotator);
        if (!System::IsValid(Fresh))
            return nullptr;
        Fresh.Beam.SetStaticMesh(BeamMesh);
        Fresh.Look = Material::CreateDynamicMaterialInstance(BeamLook, NAME_None, EMIDCreationFlags::None);
        Fresh.Beam.SetMaterial(0, Fresh.Look);
        Fresh.SetActorHiddenInGame(true);
        Actors[Index] = Fresh;
        return Fresh;
    }

    private void Switch(ATFDuelsBeamActor Actor, bool bOn)
    {
        if (!System::IsValid(Actor) || Actor.bOn == bOn)
            return;
        Actor.bOn = bOn;
        Actor.SetActorHiddenInGame(!bOn);
        if (bOn && !System::IsValid(Actor.Hum) && System::IsValid(HumSound))
        {
            Actor.Hum = UAudioComponent::Create(Actor, NAME_None);
            Actor.Hum.AttachToComponent(Actor.Root, NAME_None, EAttachmentRule::SnapToTarget, EAttachmentRule::SnapToTarget, EAttachmentRule::KeepWorld, false);
            Actor.Hum.SetSound(HumSound);
        }
        if (!System::IsValid(Actor.Hum))
            return;
        if (bOn)
            Actor.Hum.Play(0.0f);
        else
            Actor.Hum.FadeOut(0.08f, 0.0f, EAudioFaderCurve::Linear);
    }

    // Hides or shows the hands and what they hold, only on this screen.
    private void ShowHands(ADiscoveryCharacter Character, bool bShow)
    {
        if (!System::IsValid(Character) || !System::IsValid(Character.FirstPersonMesh))
            return;
        Character.FirstPersonMesh.SetHiddenInGame(!bShow, false);
        TArray<USceneComponent> Parts;
        Character.FirstPersonMesh.GetChildrenComponents(true, Parts);
        for (int32 Index = 0; Index < Parts.Num(); Index++)
        {
            UMeshComponent Part = Cast<UMeshComponent>(Parts[Index]);
            if (Part == nullptr || Cast<ATFDuelsGunView>(Part.GetOwner()) != nullptr || Cast<ATFDuelsBeamActor>(Part.GetOwner()) != nullptr)
                continue;
            Part.SetHiddenInGame(!bShow, false);
        }
    }

    // The gun hangs on the camera itself, so it stays in place however fast the player turns.
    private void UpdateGun()
    {
        ADiscoveryCharacter Seen = nullptr;
        APlayerController Local = Gameplay::GetPlayerController(0);
        if (System::IsValid(Local))
            Seen = Cast<ADiscoveryCharacter>(Local.GetViewTarget());
        if (System::IsValid(Seen) && (!TFDuelsLightning::Holds(Seen) || !Seen.IsInFirstPersonView() || Seen.IsCharacterHidden_Client() || !Health::IsAlive(Seen)))
            Seen = nullptr;
        if (Seen != nullptr && !System::IsValid(GunMesh))
        {
            GunMesh = Cast<UStaticMesh>(FSoftObjectPath("/TFDuels/Lightning/SM_LightningGun.SM_LightningGun").TryLoad());
            if (!System::IsValid(GunMesh))
                Seen = nullptr;
        }
        if (Holder != Seen)
        {
            ShowHands(Holder, true);
            Holder = Seen;
        }
        if (!System::IsValid(Holder))
        {
            if (System::IsValid(GunView) && GunView.bOn)
            {
                GunView.bOn = false;
                GunView.SetActorHiddenInGame(true);
            }
            return;
        }
        ShowHands(Holder, false);
        if (!System::IsValid(GunView))
        {
            GunView = SpawnActor(ATFDuelsGunView, FVector::ZeroVector, FRotator::ZeroRotator);
            if (!System::IsValid(GunView))
                return;
            GunView.Gun.SetStaticMesh(GunMesh);
            GunView.bOn = true;
        }
        if (GunView.GetAttachParentActor() != Holder)
            GunView.AttachToComponent(Holder.FollowCamera, NAME_None, EAttachmentRule::SnapToTarget, EAttachmentRule::SnapToTarget, EAttachmentRule::KeepWorld, false);
        // Everything further away with a narrower view, so that it always covers the same part of the screen and
        // the body never shows. Only up to a point, or the gun would reach into walls; past it, it sinks out of view.
        GunStretch = FMath::Clamp(TFDuelsLightning::View / TFDuelsLightning::HalfHeight(), 0.4, 1.6);
        FVector Along = FRotator(TFDuelsLightning::Tilt, 0.0, 0.0).GetForwardVector();
        Along.X *= GunStretch;
        GunView.Root.SetRelativeTransform(FTransform(Along.Rotation(), FVector(TFDuelsLightning::Ahead * GunStretch, 0.0, -TFDuelsLightning::Below), FVector(Along.Size(), 1.0, 1.0)));
        if (!GunView.bOn)
        {
            GunView.bOn = true;
            GunView.SetActorHiddenInGame(false);
        }
    }

    UFUNCTION(BlueprintOverride, NotBlueprintCallable)
    void Tick(float DeltaTime)
    {
        UpdateGun();
        UTFDuelsLightningState State = UTFDuelsLightningState.GetDefaultObject();
        double Now = Gameplay::GetTimeSeconds();
        for (int32 Index = 0; Index < State.Beams.Num(); Index++)
        {
            FTFDuelsBeam& Beam = State.Beams[Index];
            APawn Shooter = Beam.Shooter.Get();
            bool bOn = System::IsValid(Shooter) && Now >= Beam.LastShot && Now - Beam.LastShot < TFDuelsLightning::Hold && Health::IsAlive(Shooter);
            if (!bOn)
            {
                if (Index < Actors.Num())
                    Switch(Actors[Index], false);
                continue;
            }
            if (!Load())
                return;
            ATFDuelsBeamActor Actor = ActorFor(Index);
            if (Actor == nullptr)
                continue;

            FVector Eyes;
            FRotator Facing;
            Shooter.GetActorEyesViewPoint(Eyes, Facing);
            APlayerCameraManager Camera = Gameplay::GetPlayerCameraManager(0);
            if (Shooter.IsLocallyControlled() && Camera != nullptr)
            {
                // The player's own beam follows the crosshair in every frame.
                Eyes = Camera.GetCameraLocation();
                Beam.Shown = Camera.GetCameraRotation().GetForwardVector();
            }
            else
                Beam.Shown = (Beam.Shown + (Beam.Wanted - Beam.Shown) * FMath::Min(1.0, float64(DeltaTime) * 25.0)).GetSafeNormal();

            FVector End = Eyes + Beam.Shown * TFDuelsLightning::Range;
            TArray<AActor> Ignored;
            Ignored.Add(Shooter);
            if (Beam.Item.Get() != nullptr)
                Ignored.Add(Beam.Item.Get());
            FHitResult Hit;
            bool bHit = System::LineTraceSingle(Eyes, End, ETraceTypeQuery::TraceTypeQuery1, false, Ignored, EDrawDebugTrace::None, Hit, true, FLinearColor::Red, FLinearColor::Green, 0.0f);
            if (bHit)
                End = FVector(Hit.ImpactPoint);
            float64 Length = 0.0;
            if (Shooter == Holder)
            {
                // From between the prongs to the crosshair, and hanging on the camera like the gun.
                if (Actor.GetAttachParentActor() != Shooter)
                    Actor.AttachToComponent(Holder.FollowCamera, NAME_None, EAttachmentRule::SnapToTarget, EAttachmentRule::SnapToTarget, EAttachmentRule::KeepWorld, false);
                FRotator Nose(TFDuelsLightning::Tilt, 0.0, 0.0);
                FVector Tip = FVector(TFDuelsLightning::Ahead, 0.0, -TFDuelsLightning::Below) + Nose.GetForwardVector() * TFDuelsLightning::TipAhead + Nose.GetUpVector() * TFDuelsLightning::TipAbove;
                Tip.X *= GunStretch;
                FVector Reach = FVector(FMath::Max(Eyes.Distance(End), Tip.X + 5.0), 0.0, 0.0) - Tip;
                Length = Reach.Size();
                Actor.Root.SetRelativeTransform(FTransform(Reach.GetSafeNormal().Rotation(), Tip, FVector::OneVector));
            }
            else
            {
                if (Actor.GetAttachParentActor() != nullptr)
                    Actor.DetachFromActor(EDetachmentRule::KeepWorld, EDetachmentRule::KeepWorld, EDetachmentRule::KeepWorld);
                FVector Start = TFDuelsLightning::StartOf(Beam.Item.Get(), Eyes, Beam.Shown);
                FVector Way = End - Start;
                Length = FMath::Max(Way.Size(), 5.0);
                Actor.SetActorLocationAndRotation(Start, Way.GetSafeNormal().Rotation());
            }
            Actor.Beam.SetWorldScale3D(FVector(Length * 0.01, 1.6, 1.6));
            Actor.Look.SetScalarParameterValue(n"Reach", float32(Length));
            Actor.Look.SetScalarParameterValue(n"Slim", Shooter == Holder ? 0.8f : 0.0f);
            Actor.Spark.SetWorldLocation(End - Beam.Shown * 20.0);
            Actor.Spark.SetVisibility(bHit);
            Switch(Actor, true);
        }
    }
}
