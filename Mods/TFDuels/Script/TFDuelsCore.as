// Duel ladder. Players stand in ranked order: ranks 1-2 fight in arena 1, 3-4 in arena 2 and so on.
// All arenas start together. When every duel is decided, winners move up one arena, losers move
// down one, and the next round starts at once with a new class and gun for each pair (see
// TFDuelsGuns.as). Bot fights and challenges run beside the ladder, see TFDuelsSets.as.
// Everything here runs on the server, except the board and link classes.

struct FTFDuelsStats
{
    int32 Wins = 0;
    int32 Losses = 0;
    int32 Streak = 0;
    int32 BestStreak = 0;
    // Bullets and pellets fired during live duels, and how many of them hit the opponent.
    int32 Shots = 0;
    int32 Hits = 0;
    int32 DamageEvents = 0;
    int32 Headshots = 0;
    float64 DamageDealt = 0.0;
    float64 DamageTaken = 0.0;
    // 0 = none yet
    float64 FastestWin = 0.0;
    int32 HighestArena = 0;
}

struct FTFDuelsFighter
{
    TWeakObjectPtr<AController> Controller;
    int32 Arena = -1;
    int32 Side = 0;
    // 0 = fighting, 1 = won, 2 = lost, 3 = waiting for the next round, 4 = resting,
    // 5 = in a private pair (bot fight or challenge)
    int32 Outcome = 3;
    bool bNeedsSpawn = true;
    // Had a living body at some point this round. Without one a round never counts.
    bool bAppeared = false;
    FTFDuelsStats Stats;
    // Kept apart, so shooting the test bot does not count as real duels.
    FTFDuelsStats Practice;
    // Only this round, for the summary afterwards.
    FTFDuelsStats Now;
    // Account id, empty for bots.
    FString Account;
    // What they play with: 0 = not known yet, 1 = mouse and keyboard, 2 = controller.
    int32 Device = 0;
    // This player's all-time stats have to be sent to them again.
    bool bRecordChanged = true;
    FTFDuelsSettings Settings;
    FTFDuelsGear Gear;
    // Who chose the gun, in words.
    FString Pick;
    // When this player's preferences last decided the gun, counted in choices.
    int32 LastPick = 0;
    // Facing the bot only because nobody else is in the ladder.
    bool bAuto = false;
    // Whom they just fought in the ladder, and whether they asked to fight them again.
    TWeakObjectPtr<AController> LastOpponent;
    bool bRematch = false;
    // Agreed for the next round.
    TWeakObjectPtr<AController> RematchWith;
    TWeakObjectPtr<AController> AskedBy;
    float64 AskedUntil = 0.0;
    float64 NextChallenge = 0.0;
    // Carries key presses from this player to the server.
    TWeakObjectPtr<ATFDuelsLink> Link;
    // While resting: following somebody else's view.
    bool bWatching = false;
    TWeakObjectPtr<AController> Watched;
    // Connection as the server sees it: ms and tenths of a percent, -1 = none (a bot).
    int32 Ping = -1;
    int32 Loss = -1;
    float64 NextWatch = 0.0;
    // Modifiers of the current round, see TFDuelsMods.as, and how many rounds there were.
    int32 Mods = 0;
    int32 Rounds = 0;
    float64 NextLaunch = 0.0;
    float64 NextPush = 0.0;
    // TAKE TURNS FLYING: this player's turn, and already in the air for it.
    bool bTurn = false;
    bool bUp = false;
    // The last challenge, whether they want to play it again, and until when they can say so.
    TWeakObjectPtr<AController> AgainWith;
    bool bAgain = false;
    float64 AgainUntil = 0.0;
}

struct FTFDuelsGear
{
    EArchetypeSize Size = EArchetypeSize::Medium;
    TWeakObjectPtr<UDiscoveryItemCardDataAsset> Gun;
    TWeakObjectPtr<UDiscoveryItemCardDataAsset> Spec;
}

// One per player, only sent to that player: key presses and settings go up, what the player's
// screen shows comes down. Cells inside a text are separated by tabs.
class ATFDuelsLink : AActor
{
    // 0 = in the ladder, 1 = resting, 2 = resting and spectating, 3 = bot fight, 4 = challenge,
    // 5 = facing the bot because nobody else is in the ladder
    UPROPERTY(Replicated, BlueprintReadWrite, EditAnywhere)
    int32 Mode = 0;
    UPROPERTY(Replicated, BlueprintReadWrite, EditAnywhere)
    FString Watching;
    // Gun and who chose it.
    UPROPERTY(Replicated, BlueprintReadWrite, EditAnywhere)
    FString Pick;
    // Opponent, own wins and their wins in a private pair.
    UPROPERTY(Replicated, BlueprintReadWrite, EditAnywhere)
    FString Score;
    // The opponent, or whoever is being watched, and what they play with. Empty for bots.
    UPROPERTY(Replicated, BlueprintReadWrite, EditAnywhere)
    FString Versus;
    // Number, 1 = won or 2 = lost, opponent, own damage, accuracy and headshots, the same three of
    // the opponent, gun, what the opponent plays with.
    UPROPERTY(Replicated, BlueprintReadWrite, EditAnywhere)
    FString Summary;
    // Number, kind (REMATCH, WANTED, CHALLENGE or NONE), name, tenths of a second to show it.
    UPROPERTY(Replicated, BlueprintReadWrite, EditAnywhere)
    FString Card;
    // The current round: number, modifiers, arena, side.
    UPROPERTY(Replicated, BlueprintReadWrite, EditAnywhere)
    FString Rules;
    // Before a challenge: number, tenths of a second at the start, opponent, their modifiers,
    // they are ready, you are ready, wins needed, you may change that. Empty otherwise.
    UPROPERTY(Replicated, BlueprintReadWrite, EditAnywhere)
    FString Setup;
    // Own all-time stats, see TFDuelsRecords.
    UPROPERTY(Replicated, BlueprintReadWrite, EditAnywhere)
    FString Record;
    int32 Sent = 0;
    private float64 NextPress = 0.0;

    default
    {
        SetbReplicates(Value: true);
        SetbOnlyRelevantToOwner(true);
        SetbReplicateMovement(false);
    }

    // 0 = rest, 1 = spectate, 2 = bot fight, 3 = accept, 4 = challenge the player with this id,
    // 5 = ready for the challenge
    UFUNCTION(Server, BlueprintCallable)
    void ServerPress(int32 Key, int32 Value)
    {
        if (!System::IsServer())
            return;
        float64 Now = Gameplay::GetRealTimeSeconds();
        if (Now < NextPress)
            return;
        // Accepting only counts for a moment, so an earlier key must not hold it up.
        NextPress = Now + (Key == 3 ? 0.1 : 0.5);
        AController Player = Cast<AController>(GetOwner());
        if (Key == 0)
            TFDuelsCore::ToggleRest(Player);
        else if (Key == 1)
            TFDuelsCore::ToggleWatch(Player);
        else if (Key == 2)
            TFDuelsSets::ToggleBot(Player);
        else if (Key == 3)
            TFDuelsSets::Accept(Player);
        else if (Key == 4)
            TFDuelsSets::Challenge(Player, Value);
        else if (Key == 5)
            TFDuelsSets::Ready(Player);
    }

    // 1 = mouse and keyboard, 2 = controller.
    UFUNCTION(Server, BlueprintCallable)
    void ServerDevice(int32 Device)
    {
        int32 Index = System::IsServer() ? TFDuelsCore::IndexOf(Cast<AController>(GetOwner())) : -1;
        if (Index >= 0 && (Device == 1 || Device == 2))
            TFDuelsCore::State().Fighters[Index].Device = Device;
    }

    // See TFDuelsGuns::Write.
    UFUNCTION(Server, BlueprintCallable)
    void ServerSettings(const FString&in Text)
    {
        int32 Index = System::IsServer() ? TFDuelsCore::IndexOf(Cast<AController>(GetOwner())) : -1;
        FTFDuelsSettings Settings;
        if (Index >= 0 && TFDuelsGuns::Read(Text, Settings))
            TFDuelsCore::State().Fighters[Index].Settings = Settings;
    }
}

// One shared instance (the class default object) holds the state of the match.
// What the test bot is doing with its feet right now. All times are game time.
struct FTFDuelsStrafe
{
    float64 Started = 0.0;
    float64 Until = 0.0;
    // 1 or -1 along the line across the player's view, 0 = standing for a moment.
    float64 Side = 1.0;
    float64 LastSide = 1.0;
    // 0 = quick, 1 = even, 2 = long strafes.
    int32 Pace = 0;
    float64 PaceUntil = 0.0;
    // Which way it slowly drifts. Strafes that way last longer.
    float64 Bias = 1.0;
    float64 BiasUntil = 0.0;
    // 1 towards the player, -1 away.
    float64 Depth = 0.0;
    float64 DepthUntil = 0.0;
    float64 CrouchFrom = 0.0;
    float64 CrouchUntil = 0.0;
    float64 NextJump = 0.0;
    float64 Health = 0.0;
    float64 NextFlinch = 0.0;
}

class UTFDuelsCoreState : UObject
{
    TArray<FTFDuelsFighter> Fighters;
    TArray<FTFDuelsSet> Sets;
    TArray<FTFDuelsPlan> Plans;
    // How often somebody's preferences decided a gun.
    int32 Picks = 0;
    // How many challenges there were.
    int32 Setups = 0;
    float64 NextBot = 0.0;
    int32 Duels = 0;
    int32 Round = 0;
    bool bRunning = false;
    float64 LiveAt = 0.0;
    float64 NextNetwork = 0.0;
    int32 Ticks = 0;
    float64 NextBoard = 0.0;
    FString WorldName;
}

namespace TFDuelsCore
{
    const int32 ArenaCount = 12;
    const int32 ArenasPerRow = 4;
    // 500 m. Players are only sent to each other within 150 m, so nobody can see, hear or shoot
    // anybody in another arena. Keep in step with the blocks in Assets/TFDuels.json.
    const float64 ArenaSpacing = 50000.0;
    // The block after the last arena.
    const int32 RestArena = 12;
    // Nobody can be hurt during the first seconds of a duel.
    const float64 CountdownSeconds = 2.0;
    // After this the healthier player wins.
    const float64 DuelSeconds = 90.0;
    // Falling this far below the arena loses the duel.
    const float64 FallHeight = -800.0;

    // The practice bot.
    const FString BotName("Target Practice");
    // Only until its first duel; then it starts opposite the player like everybody else.
    const FVector BotSpot(1600.0, 0.0, 120.0);
    const FRotator BotFacing(0.0, 180.0, 0.0);
    // Turns back before the edge. The block reaches 20 m from its middle.
    const float64 BotRoom = 1500.0;

    UTFDuelsCoreState State()
    {
        return UTFDuelsCoreState.GetDefaultObject();
    }

    bool IsHere(const UWorld World)
    {
        return World != nullptr && World.GetPathName().StartsWith("/TFDuels/");
    }

    ADiscoveryPlayerState PlayerOf(const AController Controller)
    {
        return Controller == nullptr ? nullptr : Cast<ADiscoveryPlayerState>(Controller.GetPlayerState());
    }

    bool IsTestBot(const AController Controller)
    {
        ADiscoveryPlayerState Player = PlayerOf(Controller);
        return Player != nullptr && Player.IsABot() && Player.GetPlayerName() == BotName;
    }

    // Players who are still loading get a place to stand, but no duel.
    bool IsReady(const AController Controller)
    {
        ADiscoveryPlayerState Player = PlayerOf(Controller);
        return Player != nullptr && (Player.IsABot() || Player.bPlayerHasFinishedInitSteps);
    }

    bool CanFight(const FTFDuelsFighter&in Fighter)
    {
        return (Fighter.Outcome < 4 || Fighter.bAuto) && IsReady(Fighter.Controller.Get());
    }

    int32 CountReady()
    {
        int32 Count = 0;
        for (FTFDuelsFighter& Fighter : State().Fighters)
        {
            if (CanFight(Fighter))
                Count++;
        }
        return Count;
    }

    bool AreTeammates(int32 A, int32 B)
    {
        return PlayerOf(State().Fighters[A].Controller.Get()).Squad == PlayerOf(State().Fighters[B].Controller.Get()).Squad;
    }

    bool IsPawnAlive(const AController Controller)
    {
        ADiscoveryCharacter Character = Cast<ADiscoveryCharacter>(Controller.GetControlledPawn());
        return Character != nullptr && Health::IsAlive(Character);
    }

    FVector ArenaCenter(int32 Arena)
    {
        return FVector(float64(Arena % ArenasPerRow) * ArenaSpacing, float64(Arena / ArenasPerRow) * ArenaSpacing, 0.0);
    }

    FTransform SpotFor(const FTFDuelsFighter&in Fighter)
    {
        FVector Center = ArenaCenter(Fighter.Arena);
        // Resting players get places side by side.
        if (Fighter.Outcome == 4)
            return FTransform(FRotator(0.0, 0.0, 0.0), Center + FVector(-800.0, float64(IndexOf(Fighter.Controller.Get()) % 9 - 4) * 350.0, 120.0));
        float64 X = TFDuelsSets::StartDistance(Fighter.Controller.Get()) * (Fighter.Side == 0 ? -1.0 : 1.0);
        return FTransform(FRotator(0.0, Fighter.Side == 0 ? 0.0 : 180.0, 0.0), Center + FVector(X, 0.0, 120.0));
    }

    int32 IndexOf(const AController Controller)
    {
        for (int32 Index = 0; Index < State().Fighters.Num(); Index++)
        {
            if (State().Fighters[Index].Controller.Get() == Controller)
                return Index;
        }
        return -1;
    }

    FString DeviceName(int32 Device)
    {
        return Device == 2 ? FString("Controller") : (Device == 1 ? FString("MNK") : FString(""));
    }

    int32 OpponentOf(int32 Fighter)
    {
        if (State().Fighters[Fighter].Outcome == 5)
        {
            AController Controller = State().Fighters[Fighter].Controller.Get();
            int32 Pair = TFDuelsSets::SetOf(Controller);
            if (Pair < 0)
                return -1;
            AController Other = State().Sets[Pair].A.Get() == Controller ? State().Sets[Pair].B.Get() : State().Sets[Pair].A.Get();
            return Other == nullptr ? -1 : IndexOf(Other);
        }
        for (int32 Index = 0; Index < State().Fighters.Num(); Index++)
        {
            if (Index != Fighter && State().Fighters[Index].Arena == State().Fighters[Fighter].Arena && State().Fighters[Index].Outcome < 3)
                return Index;
        }
        return -1;
    }

    // When the current duel of this player starts to count, or -1 if they are not in an undecided duel.
    float64 LiveAtOf(int32 Fighter)
    {
        UTFDuelsCoreState Match = State();
        if (Match.Fighters[Fighter].Outcome == 0)
            return Match.bRunning ? Match.LiveAt : -1.0;
        int32 Pair = Match.Fighters[Fighter].Outcome == 5 ? TFDuelsSets::SetOf(Match.Fighters[Fighter].Controller.Get()) : -1;
        return Pair >= 0 && Match.Sets[Pair].bRunning ? Match.Sets[Pair].LiveAt : -1.0;
    }

    bool IsLive(int32 Fighter)
    {
        float64 LiveAt = LiveAtOf(Fighter);
        return LiveAt >= 0.0 && Gameplay::GetTimeSeconds() >= LiveAt;
    }

    // The game's big red banner is a single line that cuts off longer text.
    bool FitsBanner(const FString&in Text)
    {
        return Text.Len() <= 20;
    }

    // Short text goes on the banner, longer text to that player's chat, which wraps.
    void Say(AController To, const FString&in Text, float64 Seconds)
    {
        APlayerController Player = Cast<APlayerController>(To);
        if (Player == nullptr)
            return;
        if (!FitsBanner(Text))
        {
            RD_Chat::SendToPlayer(Player, Text, "#FFD400");
            return;
        }
        FDiscoveryClientAnnouncement Message;
        Message.Message = FText::AsCultureInvariant(Text);
        Message.UIDuration = Seconds;
        Message.Type = EAnnouncementType::Important;
        DiscoveryGameModeAnnouncement::AnnounceToPlayer(Message, To);
    }

    // ---- Loadouts ----

    bool IsAllowedGun(const UDiscoveryItemCardDataAsset Card, const UDiscoveryItemDataAsset Item)
    {
        if (Item.ItemType != EDiscoveryItemType::Weapon || Item.ItemCategory != EDiscoveryItemCategory::RangedWeapon)
            return false;
        if (Card.ItemCardVisibility != EItemCardVisibility::FrontendAndIngame)
            return false;
        // Counted as ranged weapons by the game, but not guns.
        FString Name = Card.GetName().ToString();
        if (Name.Contains("ThrowingKnives") || Name.Contains("Bow_01") || Name.Contains("Crossbow"))
            return false;
        // Left out on purpose: every shotgun, the MGL32, the minigun and the flamethrower.
        return !Name.Contains("Shotgun") && !Name.Contains("Launcher_03") && !Name.Contains("Minigun") && !Name.Contains("Flamethrower");
    }

    bool IsAllowedSpec(const UDiscoveryItemCardDataAsset Card)
    {
        FString Name = Card.GetName().ToString();
        return Name == "DA_ItemCard_EvasiveDash" || Name == "DA_ItemCard_GrappleHook" || Name == "DA_ItemCard_Shockwave";
    }

    FTFDuelsGear RandomGear()
    {
        FTFDuelsGear Gear;
        int32 Roll = FMath::RandRange(0, 2);
        Gear.Size = Roll == 0 ? EArchetypeSize::Light : (Roll == 1 ? EArchetypeSize::Medium : EArchetypeSize::Heavy);

        TArray<UDiscoveryItemCardDataAsset> Guns;
        for (UDiscoveryItemCardDataAsset Card : ItemSubsystem::Get().GetAllItemCards())
        {
            UDiscoveryItemDataAsset Item = Card != nullptr ? Card.GetItem() : nullptr;
            if (Item == nullptr || !Item.GetUsableByArchetypes().Contains(Gear.Size))
                continue;
            if (IsAllowedGun(Card, Item))
                Guns.Add(Card);
        }
        if (Guns.Num() > 0)
            Gear.Gun = Guns[FMath::RandRange(0, Guns.Num() - 1)];
        Gear.Spec = RandomSpec(Gear.Size, 0);
        return Gear;
    }

    // Wanted: 1 = dash, 2 = grapple, 0 or 3 = either. Classes without a choice ignore it.
    UDiscoveryItemCardDataAsset RandomSpec(EArchetypeSize Size, int32 Wanted)
    {
        TArray<UDiscoveryItemCardDataAsset> Specs;
        for (UDiscoveryItemCardDataAsset Card : ItemSubsystem::Get().GetAllItemCards())
        {
            UDiscoveryItemDataAsset Item = Card != nullptr ? Card.GetItem() : nullptr;
            if (Item == nullptr || !IsAllowedSpec(Card) || !Item.GetUsableByArchetypes().Contains(Size))
                continue;
            FString Name = Card.GetName().ToString();
            if ((Wanted == 1 && Name == "DA_ItemCard_GrappleHook") || (Wanted == 2 && Name == "DA_ItemCard_EvasiveDash"))
                continue;
            Specs.Add(Card);
        }
        return Specs.Num() == 0 ? nullptr : Specs[FMath::RandRange(0, Specs.Num() - 1)];
    }

    FString NameOf(UDiscoveryItemCardDataAsset Card)
    {
        if (Card == nullptr)
            return "";
        UInventoryItemMetaData Info = UIMetaDataHelper::GetInventoryItemMetaData(Card.PersistenceDataAsset);
        if (Info != nullptr && !Info.ItemName.IsEmpty())
            return Info.ItemName.ToString();
        return Card.GetName().ToString().Replace("DA_ItemCard_", "");
    }

    // Only a gun and, for Light and Medium, one of the allowed specializations. No gadgets.
    void Equip(AController Controller, const FTFDuelsGear&in Gear)
    {
        ADiscoveryPlayerState Player = PlayerOf(Controller);
        if (Player == nullptr)
            return;
        FContestantPack Pack = Player.GetSelectedContestantPack();
        if (!Pack.IsPopulated())
            Pack = ContestantPackUtils::CreateEmptyContestantPack(Gear.Size);
        Pack.SetArchetype(ContestantPackUtils::GetArchetypeAsset(Gear.Size));
        Pack.Deck = ContestantPackUtils::CreateEmptyDeck();
        for (FDeckSlot& Slot : Pack.Deck.LoadoutSlots)
        {
            if (Slot.SlotItemTypes.Contains(EDiscoveryItemType::Weapon))
                Slot.ItemCard = Gear.Gun.Get();
            else if (Slot.SlotItemTypes.Contains(EDiscoveryItemType::Skill))
                Slot.ItemCard = Gear.Spec.Get();
        }
        Player.PlayerPackSelectionComponent.SetPlayerPackSelectionMode_Server(EContestantPackSelectionMode::None);
        Player.SetContestantPack_Server(Pack, false, true);
    }

    void Spawn(FTFDuelsFighter&inout Fighter)
    {
        AController Controller = Fighter.Controller.Get();
        AAmortizedRespawnSystem Respawns = DiscoveryGAF::GetInstance().GetAmortizedRespawnSystem();
        if (Controller == nullptr || Respawns == nullptr || Fighter.Arena < 0)
            return;
        Equip(Controller, Fighter.Gear);
        APawn Old = Controller.GetControlledPawn();
        if (Old != nullptr)
        {
            DiscoveryPawnManager::DeactivatePawn(Controller, Old);
            Controller.UnPossess();
        }
        Respawns.RestartPlayerAtTransform(Controller, SpotFor(Fighter));
        Fighter.bNeedsSpawn = false;
    }

    // The duels choose the loadouts, so never let the game open its loadout menu. It does so for
    // players who join a running match for the first time.
    //@HookPrefix(UPlayerContestantPackSelectionComponent::SetPlayerPackSelectionMode_Server)
    bool BeforeSetPackSelectionMode(UPlayerContestantPackSelectionComponent __instance, const EContestantPackSelectionMode InMode)
    {
        return InMode == EContestantPackSelectionMode::None || !IsHere(__instance.GetWorld());
    }

    // ---- Rest ----

    void UpdateLink(FTFDuelsFighter&inout Fighter)
    {
        APlayerController Player = Cast<APlayerController>(Fighter.Controller.Get());
        if (Player == nullptr)
            return;
        ATFDuelsLink Link = Fighter.Link.Get();
        if (Link == nullptr)
        {
            Link = SpawnActor(ATFDuelsLink, FVector::ZeroVector, FRotator::ZeroRotator, NAME_None, false, Cast<ULevel>(nullptr), Player, Cast<APawn>(nullptr));
            if (Link == nullptr)
                return;
            Link.SetOwner(Player);
            Fighter.Link = Link;
        }
        int32 Mode = Fighter.Outcome != 4 ? 0 : (Fighter.bWatching ? 2 : 1);
        if (Fighter.Outcome == 5)
            Mode = Fighter.bAuto ? 5 : (TFDuelsSets::IsWithBot(Player) ? 3 : 4);
        ADiscoveryPlayerState Seen = Mode == 2 ? PlayerOf(Fighter.Watched.Get()) : nullptr;
        FString Watching = Seen == nullptr ? "" : Seen.GetPlayerName();
        FString Pick = Fighter.Pick.IsEmpty() ? "" : NameOf(Fighter.Gear.Gun.Get()) + "\t" + Fighter.Pick;
        FString Score = TFDuelsSets::ScoreFor(Player);
        // Whoever watches somebody sees that player's round.
        int32 Shown = Mode == 2 && Fighter.Watched.Get() != nullptr ? IndexOf(Fighter.Watched.Get()) : -1;
        FString Rules = TFDuelsMods::RulesOf(Shown < 0 ? Fighter : State().Fighters[Shown]);
        FString Setup = TFDuelsSets::SetupFor(Player);
        int32 Rival = Shown;
        if (Fighter.Outcome < 3 || Fighter.Outcome == 5)
            Rival = OpponentOf(IndexOf(Player));
        ADiscoveryPlayerState Other = Rival < 0 ? nullptr : PlayerOf(State().Fighters[Rival].Controller.Get());
        FString Versus;
        if (Other != nullptr && !Other.IsABot())
        {
            Versus = TFDuelsBoard::CleanName(Other);
            TFDuelsBoard::AddCell(Versus, State().Fighters[Rival].Device);
        }
        bool bNews = Link.Versus != Versus || Link.Mode != Mode || Link.Watching != Watching || Link.Pick != Pick || Link.Score != Score || Link.Rules != Rules || Link.Setup != Setup;
        if (Fighter.bRecordChanged)
        {
            Fighter.bRecordChanged = false;
            Link.Record = TFDuelsRecords::Own(Fighter.Account);
            bNews = true;
        }
        if (!bNews)
            return;
        Link.Mode = Mode;
        Link.Watching = Watching;
        Link.Versus = Versus;
        Link.Pick = Pick;
        Link.Score = Score;
        Link.Rules = Rules;
        Link.Setup = Setup;
        Link.ForceNetUpdate();
    }

    // The small card at the bottom of the screen. Seconds 0 takes it away.
    void SendCard(int32 Fighter, const FString&in Kind, const FString&in Name, float64 Seconds)
    {
        ATFDuelsLink Link = State().Fighters[Fighter].Link.Get();
        if (Link == nullptr)
            return;
        Link.Sent++;
        FString Text;
        Text.Append(Link.Sent);
        Text += "\t" + Kind + "\t" + (Name.IsEmpty() ? "?" : Name);
        TFDuelsBoard::AddCell(Text, FMath::RoundToInt(Seconds * 10.0));
        Link.Card = Text;
        Link.ForceNetUpdate();
    }

    void AddFacts(FString&inout Text, const FTFDuelsStats&in Stats)
    {
        TFDuelsBoard::AddCell(Text, FMath::RoundToInt(Stats.DamageDealt));
        TFDuelsBoard::AddCell(Text, TFDuelsBoard::Percent(Stats.Hits, Stats.Shots));
        TFDuelsBoard::AddCell(Text, Stats.Headshots);
    }

    void SendSummary(int32 Fighter, int32 Opponent, bool bWon)
    {
        FTFDuelsFighter& Player = State().Fighters[Fighter];
        ATFDuelsLink Link = Player.Link.Get();
        if (Link == nullptr)
            return;
        Link.Sent++;
        FString Text;
        Text.Append(Link.Sent);
        TFDuelsBoard::AddCell(Text, bWon ? 1 : 2);
        Text += "\t" + TFDuelsBoard::CleanName(PlayerOf(State().Fighters[Opponent].Controller.Get()));
        AddFacts(Text, Player.Now);
        AddFacts(Text, State().Fighters[Opponent].Now);
        Text += "\t" + NameOf(Player.Gear.Gun.Get());
        TFDuelsBoard::AddCell(Text, State().Fighters[Opponent].Device);
        Link.Summary = Text;
        Link.ForceNetUpdate();
    }

    void SendSummaries(int32 Winner, int32 Loser)
    {
        SendSummary(Winner, Loser, true);
        SendSummary(Loser, Winner, false);
    }

    USpectatorManagerComponent WatchManager()
    {
        ADiscoveryGameMode Mode = Cast<ADiscoveryGameMode>(Gameplay::GetGameMode());
        return Mode == nullptr ? nullptr : Mode.SpectatorManagerComponent;
    }

    void StopWatching(FTFDuelsFighter&inout Fighter)
    {
        if (!Fighter.bWatching)
            return;
        Fighter.bWatching = false;
        Fighter.Watched = nullptr;
        ADiscoveryPlayerState Player = PlayerOf(Fighter.Controller.Get());
        USpectatorManagerComponent Manager = WatchManager();
        if (Player != nullptr && Manager != nullptr)
            Manager.TryRequestExitSpectator(Player);
        Fighter.bNeedsSpawn = true;
    }

    // Leaving in the middle of a duel loses it.
    void ToggleRest(AController Controller)
    {
        UTFDuelsCoreState Match = State();
        int32 Index = Controller == nullptr ? -1 : IndexOf(Controller);
        if (Index < 0 || !Match.bRunning || !IsReady(Controller))
            return;
        FTFDuelsFighter& Fighter = Match.Fighters[Index];
        if (Fighter.Outcome == 5)
        {
            int32 Pair = TFDuelsSets::SetOf(Controller);
            bool bBack = Pair >= 0 && Match.Sets[Pair].bBot && !Match.Sets[Pair].bAuto;
            // Leaving a challenge early loses the duel that is going on, but not before it started.
            if (Pair >= 0 && Match.Sets[Pair].bSetup)
                Say(Match.Sets[Pair].A.Get() == Controller ? Match.Sets[Pair].B.Get() : Match.Sets[Pair].A.Get(), "THEY LEFT", 3.0);
            else if (Pair >= 0 && !Match.Sets[Pair].bBot)
            {
                int32 Other = OpponentOf(Index);
                if (Other >= 0 && Match.Sets[Pair].bRunning)
                    CountResult(Other, -1);
                CountResult(-1, Index);
                Say(Match.Sets[Pair].A.Get() == Controller ? Match.Sets[Pair].B.Get() : Match.Sets[Pair].A.Get(), "THEY GAVE UP", 3.0);
            }
            if (Pair >= 0)
                TFDuelsSets::End(Pair);
            Fighter.Outcome = bBack ? 3 : 4;
            Fighter.Arena = bBack ? FMath::Min(Match.Duels, ArenaCount - 1) : RestArena;
            Fighter.bNeedsSpawn = true;
            Say(Controller, bBack ? "BACK IN NEXT ROUND" : "RESTING", 3.0);
            return;
        }
        if (Fighter.Outcome == 4)
        {
            StopWatching(Fighter);
            Fighter.Outcome = 3;
            Fighter.Arena = FMath::Min(Match.Duels, ArenaCount - 1);
            Fighter.bNeedsSpawn = true;
            Say(Controller, "BACK IN NEXT ROUND", 3.0);
            return;
        }
        if (Fighter.Outcome == 0)
        {
            int32 Opponent = OpponentOf(Index);
            if (Opponent >= 0 && Match.Fighters[Opponent].Outcome == 0)
                Decide(Opponent, -1);
            CountResult(-1, Index);
        }
        Fighter.Outcome = 4;
        Fighter.Arena = RestArena;
        Fighter.bNeedsSpawn = true;
        Fighter.bRematch = false;
        Fighter.LastOpponent = nullptr;
        Fighter.Gear = TFDuelsGuns::PickFor(Fighter.Settings);
        Fighter.Pick = "";
        Fighter.Mods = 0;
        Say(Controller, "RESTING", 3.0);
    }

    void ToggleWatch(AController Controller)
    {
        int32 Index = Controller == nullptr ? -1 : IndexOf(Controller);
        if (Index < 0 || State().Fighters[Index].Outcome != 4)
            return;
        FTFDuelsFighter& Fighter = State().Fighters[Index];
        if (Fighter.bWatching)
        {
            StopWatching(Fighter);
            return;
        }
        Fighter.Watched = nullptr;
        Fighter.NextWatch = 0.0;
        if (PickWatched(Index, 1))
            Fighter.bWatching = true;
        else
            Say(Controller, "NO FIGHT TO WATCH", 2.0);
    }

    // The next (1) or previous (-1) player who is not resting.
    bool PickWatched(int32 Index, int32 Direction)
    {
        UTFDuelsCoreState Match = State();
        int32 Count = Match.Fighters.Num();
        AController Old = Match.Fighters[Index].Watched.Get();
        int32 From = Old == nullptr ? -1 : IndexOf(Old);
        if (From < 0)
            From = Direction > 0 ? Count - 1 : 0;
        for (int32 Step = 1; Step <= Count; Step++)
        {
            int32 Other = (From + Direction * Step + Count * 2) % Count;
            if (Other == Index || Match.Fighters[Other].Outcome == 4 || !IsPawnAlive(Match.Fighters[Other].Controller.Get()))
                continue;
            Match.Fighters[Index].Watched = Match.Fighters[Other].Controller;
            Match.Fighters[Index].NextWatch = 0.0;
            return true;
        }
        return false;
    }

    // Keeps the camera on the same player through deaths and new rounds.
    void UpdateWatching(int32 Index)
    {
        FTFDuelsFighter& Fighter = State().Fighters[Index];
        float64 Now = Gameplay::GetTimeSeconds();
        if (Now < Fighter.NextWatch)
            return;
        Fighter.NextWatch = Now + 0.2;
        int32 Target = Fighter.Watched.Get() == nullptr ? -1 : IndexOf(Fighter.Watched.Get());
        if (Target < 0 || State().Fighters[Target].Outcome == 4)
        {
            if (!PickWatched(Index, 1))
            {
                StopWatching(Fighter);
                Say(Fighter.Controller.Get(), "NO FIGHT TO WATCH", 2.0);
            }
            return;
        }
        AController Watched = Fighter.Watched.Get();
        if (!IsPawnAlive(Watched))
            return;
        USpectatorManagerComponent Manager = WatchManager();
        ADiscoverySpectatorFollowPlayerPawn Camera = Cast<ADiscoverySpectatorFollowPlayerPawn>(Fighter.Controller.Get().GetControlledPawn());
        if (Manager == nullptr || (Camera != nullptr && Camera.SpectatedPawnInfo.GetSpectatedActor() == Watched.GetControlledPawn()))
            return;
        if (Camera != nullptr)
        {
            Camera.OnRequestNewPawn.UnbindObject(Manager);
            Camera.OnSpectatedPawnDestroyed.UnbindObject(Manager);
        }
        Manager.TryRequestFollowPlayerSpectator(PlayerOf(Fighter.Controller.Get()), PlayerOf(Watched));
    }

    bool IsRestingPlayer(const ADiscoveryPlayerState Player)
    {
        if (Player == nullptr || !IsHere(Player.GetWorld()))
            return false;
        int32 Index = IndexOf(Cast<AController>(Player.GetOwner()));
        return Index >= 0 && State().Fighters[Index].Outcome == 4;
    }

    // Left and right mouse button while spectating. The game only offers your own teammates.
    //@HookPrefix(USpectatorManagerComponent::OnSpectatorRequestNewPawn)
    bool BeforeRequestNewPawn(ADiscoveryPlayerState SpectatingPlayerState, const int32 Direction)
    {
        if (!IsRestingPlayer(SpectatingPlayerState))
            return true;
        PickWatched(IndexOf(Cast<AController>(SpectatingPlayerState.GetOwner())), Direction < 0 ? -1 : 1);
        return false;
    }

    // UpdateWatching picks the player up again after the respawn.
    //@HookPrefix(USpectatorManagerComponent::OnSpectatedPawnDestroyed)
    bool BeforeSpectatedPawnDestroyed(ADiscoveryPlayerState SpectatingPlayerState)
    {
        return !IsRestingPlayer(SpectatingPlayerState);
    }

    // ---- Practice bot ----

    bool Chance(float64 Share)
    {
        return FMath::RandRange(0.0, 1.0) < Share;
    }

    // The strafe lengths come from strafe trainers: real top players average about 0.3 s with a
    // tail up to 1.5 s, and the usual aim-training bots mix 0.2-0.5 s with 0.5-1.0 s, changing pace
    // every 1-2.5 s. Plain left-right spam is easy to hit by aiming at its middle, so there is a
    // slow drift to one side as well. The bot needs 0.4 s to turn around at full speed.
    // Speed: 1 = slow, 2 = normal, 3 = fast.
    void PickStrafe(FTFDuelsStrafe&inout Strafe, float64 Now, float64 Range, const FVector&in Off, const FVector&in Right, int32 Speed)
    {
        // 0 up to 8 m, 1 from 25 m. The same strafe looks smaller from far away.
        float64 Far = FMath::Clamp((Range - 800.0) / 1700.0, 0.0, 1.0);
        if (Now >= Strafe.PaceUntil)
        {
            Strafe.Pace = Chance(0.55 - 0.25 * Far) ? 0 : (Chance(0.6 - 0.15 * Far) ? 1 : 2);
            Strafe.PaceUntil = Now + FMath::RandRange(1.0, 2.5);
        }
        if (Now >= Strafe.BiasUntil)
        {
            Strafe.Bias = Chance(0.5) ? 1.0 : -1.0;
            Strafe.BiasUntil = Now + FMath::RandRange(2.0, 5.0);
        }

        float64 Length = 0.0;
        if (Strafe.Side != 0.0 && Chance(0.09))
        {
            // Lets go for a moment, as if turning back.
            Strafe.Side = 0.0;
            Length = FMath::RandRange(0.08, 0.2);
        }
        else
        {
            // After letting go it often carries on the same way: a fake.
            Strafe.Side = Chance(Strafe.Side == 0.0 ? 0.6 : 0.1) ? Strafe.LastSide : -Strafe.LastSide;
            if (Strafe.Pace == 0)
                Length = FMath::RandRange(0.18, 0.4);
            else if (Strafe.Pace == 1)
                Length = FMath::RandRange(0.3, 0.6);
            else
                Length = FMath::RandRange(0.55, 0.95 + 0.3 * Far);
            if (Strafe.Side == Strafe.Bias)
                Length *= 1.3;
            Length *= Speed == 1 ? 1.8 : (Speed == 3 ? 0.75 : 1.0);
            // Turns back at a different distance from the edge each time.
            FVector End = Off + Right * (Strafe.Side * Length * 350.0);
            float64 Room = FMath::RandRange(BotRoom - 300.0, BotRoom);
            if (FMath::Max(FMath::Abs(End.X), FMath::Abs(End.Y)) > Room && Off.DotProduct(Right) * Strafe.Side > 0.0)
            {
                Strafe.Side = -Strafe.Side;
                Strafe.Bias = Strafe.Side;
            }
            Strafe.LastSide = Strafe.Side;
        }
        Strafe.Started = Now;
        Strafe.Until = Now + Length;
    }

    // Players react to being hit, after a human delay and not every time. Automatic guns hit all the
    // time, so not again for a while.
    void Flinch(FTFDuelsStrafe&inout Strafe, float64 Now, float64 Health)
    {
        if (Health < Strafe.Health - 0.5 && Now >= Strafe.NextFlinch)
        {
            float64 Delay = FMath::RandRange(0.25, 0.35);
            if (Chance(0.5))
                Strafe.Until = FMath::Min(Strafe.Until, Now + Delay);
            Strafe.NextFlinch = Now + FMath::RandRange(1.5, 2.5);
        }
        Strafe.Health = Health;
    }

    // The game only listens to crouch and jump keys from a player's own computer, so do on the
    // server what those keys lead to.
    void SetCrouch(ADiscoveryCharacter Body, bool bCrouch)
    {
        if (bCrouch == Body.IsCrouching())
            return;
        if (bCrouch)
        {
            Body.AbilitySystem.TryActivateAbilityByClass(UDiscoveryCharacterAbilityCrouchAttemptHold, true);
            return;
        }
        FGameplayTagContainer Stop;
        Stop.AddTag(GameplayTags::Ability_Crouch_Attempt);
        FGameplayTagContainer Keep;
        Body.AbilitySystem.CancelAbilitiesByTags(Stop, Keep, Cast<UGameplayAbility>(nullptr));
    }

    // The bot's controller calls this every tick to let go of a trigger its own AI is not
    // holding. That AI is switched off, so do the moving and shooting here.
    //@HookPrefix(AAIBotController::ReleaseStalePrimaryFire_Server)
    bool BeforeReleaseStalePrimaryFire(AAIBotController __instance)
    {
        if (!IsHere(__instance.GetWorld()) || !IsTestBot(__instance))
            return true;
        ADiscoveryCharacter Body = Cast<ADiscoveryCharacter>(__instance.GetControlledPawn());
        int32 Index = IndexOf(__instance);
        if (Body == nullptr || Index < 0 || State().Fighters[Index].Arena < 0 || !IsPawnAlive(__instance))
            return true;
        int32 Opponent = OpponentOf(Index);
        AController Enemy = Opponent < 0 ? nullptr : State().Fighters[Opponent].Controller.Get();
        APawn Player = Enemy == nullptr ? nullptr : Enemy.GetControlledPawn();
        if (Player == nullptr)
            return true;

        FVector Forward = Player.GetActorLocation() - Body.GetActorLocation();
        Forward.Z = 0.0;
        float64 Range = Forward.Size();
        if (Range < 1.0)
            return true;
        Forward = Forward / Range;
        FVector Right(-Forward.Y, Forward.X, 0.0);

        int32 Pair = TFDuelsSets::SetOf(__instance);
        if (Pair < 0)
            return true;
        FTFDuelsSettings Settings = TFDuelsSets::SettingsFor(__instance);
        bool bShoots = TFDuelsBotAim::Shoot(__instance, Body, Player, Index, Settings.Accuracy);
        __instance.SetControlRotation(bShoots ? (Player.GetActorLocation() - Body.GetActorLocation()).Rotation() : Forward.Rotation());
        // The game would let go of the trigger.
        bool bLetGame = !bShoots;
        if (Settings.Moves == 0)
        {
            SetCrouch(Body, false);
            return bLetGame;
        }

        FTFDuelsStrafe& Strafe = State().Sets[Pair].Strafe;
        float64 Now = Gameplay::GetTimeSeconds();
        FVector Off = Body.GetActorLocation() - ArenaCenter(State().Fighters[Index].Arena);
        Flinch(Strafe, Now, float64(Body.HealthComponent.GetHealth()));
        if (Now >= Strafe.Until)
            PickStrafe(Strafe, Now, Range, Off, Right, Settings.Moves);
        if (Now >= Strafe.DepthUntil)
        {
            // Forward and back on their own clock. Random, but not in the player's face or far away.
            float64 Near = Settings.Distance == 1 ? 500.0 : (Settings.Distance == 2 ? 1300.0 : (Settings.Distance == 3 ? 2500.0 : 700.0));
            float64 Far = Settings.Distance == 1 ? 1100.0 : (Settings.Distance == 2 ? 2300.0 : (Settings.Distance == 3 ? 3800.0 : 2800.0));
            float64 Way = Range < Near ? -1.0 : (Range > Far ? 1.0 : (Chance(0.5) ? 1.0 : -1.0));
            Strafe.Depth = Chance(0.45) ? Way : 0.0;
            Strafe.DepthUntil = Now + FMath::RandRange(0.5, 1.5);
        }
        if (Now >= Strafe.CrouchUntil)
        {
            Strafe.CrouchFrom = Now + FMath::RandRange(2.0, 6.0);
            Strafe.CrouchUntil = Strafe.CrouchFrom + FMath::RandRange(0.25, 0.6);
        }
        bool bCrouch = Settings.Jumps == 1 && Now >= Strafe.CrouchFrom;
        SetCrouch(Body, bCrouch);
        if (Strafe.NextJump == 0.0)
            Strafe.NextJump = Now + FMath::RandRange(4.0, 12.0);
        else if (Settings.Jumps == 1 && Now >= Strafe.NextJump && !bCrouch && Body.GetPredictedMovementMode() == EMovementMode::MOVE_Walking)
        {
            Body.LaunchCharacter(FVector(0.0, 0.0, 550.0), false, true);
            Strafe.NextJump = Now + FMath::RandRange(7.0, 15.0);
        }

        // Forward or back only as part of a strafe: straight at the player is easy to hit.
        FVector Move = Strafe.Side == 0.0 ? FVector::ZeroVector : Right * Strafe.Side + Forward * Strafe.Depth;
        // Never off the block: near an edge, only what leads back to the middle.
        if ((Off.X > BotRoom && Move.X > 0.0) || (Off.X < -BotRoom && Move.X < 0.0))
            Move.X = -Move.X;
        if ((Off.Y > BotRoom && Move.Y > 0.0) || (Off.Y < -BotRoom && Move.Y < 0.0))
            Move.Y = -Move.Y;
        // The same for the lines of a modifier.
        FVector Back = TFDuelsMods::Inward(State().Fighters[Index].Mods, State().Fighters[Index].Side, Off, 120.0);
        if (Back.Size() > 1.0)
            Move = Back;
        if (Move.Size() > 0.01)
            Body.AddMovementInput(Move.GetSafeNormal(), Settings.Moves == 1 ? 0.5f : (bCrouch ? 0.7f : 1.0f), false);
        return bLetGame;
    }

    // ---- Rounds ----

    void OrderFighters()
    {
        UTFDuelsCoreState Match = State();
        TArray<FTFDuelsFighter> Ordered;
        for (FTFDuelsFighter& Fighter : Match.Fighters)
        {
            if (CanFight(Fighter))
                Ordered.Add(Fighter);
        }
        for (FTFDuelsFighter& Fighter : Match.Fighters)
        {
            if (!CanFight(Fighter))
                Ordered.Add(Fighter);
        }
        Match.Fighters = Ordered;
        Match.Duels = FMath::Min(CountReady() / 2, ArenaCount);

        // Players who both asked for a rematch: whoever stands beside the first one trades places
        // with the second one.
        for (int32 Index = 0; Index < Match.Duels * 2; Index++)
        {
            AController Wanted = Match.Fighters[Index].RematchWith.Get();
            int32 Other = Wanted == nullptr ? -1 : IndexOf(Wanted);
            int32 Beside = Index % 2 == 0 ? Index + 1 : Index - 1;
            Match.Fighters[Index].RematchWith = nullptr;
            if (Other < 0 || !CanFight(Match.Fighters[Other]))
                continue;
            Match.Fighters[Other].RematchWith = nullptr;
            if (Other != Beside)
                Match.Fighters.Swap(Beside, Other);
        }

        // Teammates cannot hurt each other (with many players some share a team), so trade
        // places with the nearest player that leaves both duels with real opponents.
        for (int32 Duel = 0; Duel < Match.Duels; Duel++)
        {
            int32 Second = Duel * 2 + 1;
            if (!AreTeammates(Second - 1, Second))
                continue;
            // Look one place down, one up, two down, two up and so on.
            for (int32 Step = 2; Step < Match.Duels * 4; Step++)
            {
                int32 Distance = Step / 2;
                int32 Other = Step % 2 == 0 ? Second + Distance : Second - Distance;
                int32 Partner = Other % 2 == 0 ? Other + 1 : Other - 1;
                if (Other < 0 || Other >= Match.Duels * 2 || Other == Second - 1 || AreTeammates(Second - 1, Other) || AreTeammates(Second, Partner))
                    continue;
                Match.Fighters.Swap(Second, Other);
                break;
            }
        }
    }

    void StartRound()
    {
        UTFDuelsCoreState Match = State();
        // Whoever fights the bot only because they were alone has to be free before the pairing.
        if (CountReady() > 1)
            TFDuelsSets::UpdateAlone();
        Match.Round++;
        OrderFighters();
        for (int32 Index = 0; Index < Match.Fighters.Num(); Index++)
        {
            FTFDuelsFighter& Fighter = Match.Fighters[Index];
            if (Fighter.Outcome >= 4)
                continue;
            bool bFights = Index < Match.Duels * 2;
            Fighter.Arena = bFights ? Index / 2 : FMath::Min(Match.Duels, ArenaCount - 1);
            Fighter.Side = (Index + Match.Round) % 2;
            Fighter.Outcome = bFights ? 0 : 3;
            Fighter.bNeedsSpawn = true;
            Fighter.bAppeared = false;
            Fighter.bRematch = false;
            Fighter.Now = FTFDuelsStats();
            if (!bFights)
            {
                Fighter.Gear = TFDuelsGuns::PickFor(Fighter.Settings);
                Fighter.Pick = "";
                Fighter.Mods = 0;
            }
            else if (Index % 2 == 1)
            {
                TFDuelsGuns::PickShared(Index - 1, Index);
                TFDuelsMods::Begin(Index - 1, Index, Match.Fighters[Index - 1].Settings.Mods, Fighter.Settings.Mods, false);
            }
            FTFDuelsStats& Stats = StatsOf(Index);
            if (bFights && (Stats.HighestArena == 0 || Fighter.Arena + 1 < Stats.HighestArena))
                Stats.HighestArena = Fighter.Arena + 1;
        }
        Match.bRunning = true;
        Match.LiveAt = Gameplay::GetTimeSeconds() + CountdownSeconds;

        for (int32 Index = 0; Index < Match.Fighters.Num(); Index++)
        {
            FTFDuelsFighter& Fighter = Match.Fighters[Index];
            if (Fighter.Outcome >= 4)
                continue;
            int32 Opponent = OpponentOf(Index);
            OfferRematch(Index, Opponent);
            FString Text = "WAITING FOR OPPONENT";
            if (Fighter.Outcome != 3 && Opponent >= 0)
            {
                Text = "VS " + PlayerOf(Match.Fighters[Opponent].Controller.Get()).GetPlayerName();
                if (!FitsBanner(Text))
                    Text = Text.Left(17) + "...";
            }
            Say(Fighter.Controller.Get(), Text, 4.0);
        }
        FString Line = "[TFDuels] Round ";
        Line.Append(Match.Round);
        Line += ", duels: ";
        Line.Append(Match.Duels);
        Log(Line);
    }

    // Only while nobody can be hurt yet, and not if they face each other again anyway.
    void OfferRematch(int32 Index, int32 Opponent)
    {
        AController Last = State().Fighters[Index].LastOpponent.Get();
        int32 Other = Last == nullptr ? -1 : IndexOf(Last);
        if (Other < 0 || Other == Opponent || State().Fighters[Other].Outcome >= 4)
        {
            State().Fighters[Index].LastOpponent = nullptr;
            return;
        }
        SendCard(Index, "REMATCH", TFDuelsBoard::CleanName(PlayerOf(Last)), CountdownSeconds);
    }

    void AskRematch(int32 Index)
    {
        UTFDuelsCoreState Match = State();
        AController Last = Match.Fighters[Index].LastOpponent.Get();
        int32 Other = Last == nullptr ? -1 : IndexOf(Last);
        // A little longer than shown, for slow connections.
        if (Other < 0 || Match.Fighters[Index].bRematch || Match.Fighters[Index].Outcome >= 4 || Match.Fighters[Other].Outcome >= 4 || Gameplay::GetTimeSeconds() > Match.LiveAt + 0.5)
            return;
        Match.Fighters[Index].bRematch = true;
        if (Match.Fighters[Other].bRematch)
        {
            Match.Fighters[Index].RematchWith = Last;
            Match.Fighters[Other].RematchWith = Match.Fighters[Index].Controller;
            SendCard(Index, "NONE", "", 0.0);
            SendCard(Other, "NONE", "", 0.0);
            Say(Match.Fighters[Index].Controller.Get(), "REMATCH NEXT ROUND", 2.0);
            Say(Last, "REMATCH NEXT ROUND", 2.0);
            return;
        }
        float64 Left = FMath::Max(0.5, Match.LiveAt - Gameplay::GetTimeSeconds());
        SendCard(Index, "ASKED", TFDuelsBoard::CleanName(PlayerOf(Last)), Left);
        SendCard(Other, "WANTED", TFDuelsBoard::CleanName(PlayerOf(Match.Fighters[Index].Controller.Get())), Left);
    }

    // Winners go one arena up, losers one down. Anybody without an opponent joins at the bottom.
    void FinishRound()
    {
        UTFDuelsCoreState Match = State();
        TArray<FTFDuelsFighter> Winners;
        TArray<FTFDuelsFighter> Losers;
        TArray<FTFDuelsFighter> Waiting;
        TArray<FTFDuelsFighter> Resting;
        Winners.SetNum(Match.Duels);
        Losers.SetNum(Match.Duels);
        for (FTFDuelsFighter& Fighter : Match.Fighters)
        {
            if (Fighter.Outcome == 1)
                Winners[Fighter.Arena] = Fighter;
            else if (Fighter.Outcome == 2)
                Losers[Fighter.Arena] = Fighter;
            else if (Fighter.Outcome >= 4)
                Resting.Add(Fighter);
            else
                Waiting.Add(Fighter);
        }

        TArray<FTFDuelsFighter> Next;
        for (int32 Arena = 0; Arena < Match.Duels; Arena++)
        {
            Next.Add(Winners[Arena]);
            if (Arena > 0)
                Next.Add(Losers[Arena - 1]);
        }
        if (Waiting.Num() > 0)
            Next.Add(Waiting[0]);
        if (Match.Duels > 0)
            Next.Add(Losers[Match.Duels - 1]);
        for (int32 Index = 1; Index < Waiting.Num(); Index++)
            Next.Add(Waiting[Index]);
        for (FTFDuelsFighter& Fighter : Resting)
            Next.Add(Fighter);

        // Places left empty by players who quit.
        for (int32 Index = Next.Num() - 1; Index >= 0; Index--)
        {
            if (Next[Index].Controller.Get() == nullptr)
                Next.RemoveAt(Index);
        }
        Match.Fighters = Next;
        Match.bRunning = false;
    }

    // ---- Stats ----

    FTFDuelsStats& StatsOf(int32 Index)
    {
        if (State().Fighters[Index].Outcome == 5 && TFDuelsSets::IsWithBot(State().Fighters[Index].Controller.Get()))
            return State().Fighters[Index].Practice;
        return State().Fighters[Index].Stats;
    }

    // Index of a player who is in a duel that has started and is not decided, or -1.
    int32 LiveFighter(const AController Controller)
    {
        int32 Index = Controller == nullptr ? -1 : IndexOf(Controller);
        return Index >= 0 && IsLive(Index) ? Index : -1;
    }

    // Call this while the duel still runs. -1 = that player quit.
    void CountResult(int32 Winner, int32 Loser)
    {
        int32 Known = Winner >= 0 ? Winner : Loser;
        bool bPeople = Known >= 0 && !TFDuelsSets::IsWithBot(State().Fighters[Known].Controller.Get());
        if (Winner >= 0)
        {
            FTFDuelsStats& Won = StatsOf(Winner);
            Won.Wins++;
            Won.Streak++;
            Won.BestStreak = FMath::Max(Won.BestStreak, Won.Streak);
            float64 Seconds = FMath::Max(0.1, Gameplay::GetTimeSeconds() - LiveAtOf(Winner));
            // An opponent who quit is a win, but not a fast one.
            if (Loser >= 0 && (Won.FastestWin <= 0.0 || Seconds < Won.FastestWin))
                Won.FastestWin = Seconds;
            if (bPeople)
                TFDuelsRecords::AddDuel(Winner, true, Loser >= 0 ? Seconds : 0.0);
        }
        if (Loser >= 0)
        {
            FTFDuelsStats& Lost = StatsOf(Loser);
            Lost.Losses++;
            Lost.Streak = 0;
            if (bPeople)
                TFDuelsRecords::AddDuel(Loser, false, 0.0);
        }
    }

    //@HookPostfix(ABallisticSystem::RegisterProjectile)
    void AfterShot(const FBallisticSpawnRequestParams&inout RequestParams)
    {
        APawn Shooter = Cast<APawn>(RequestParams.InstigatorData.GetInstigator());
        if (!System::IsServer() || Shooter == nullptr || !IsHere(Shooter.GetWorld()))
            return;
        int32 Index = LiveFighter(Shooter.GetController());
        if (Index < 0)
            return;
        StatsOf(Index).Shots += RequestParams.OriginAndDirections.Directions.Num();
        State().Fighters[Index].Now.Shots += RequestParams.OriginAndDirections.Directions.Num();
    }

    //@HookPrefix(ABallisticSystem::HitBehaviour_Server)
    void BeforeHit(const FBallisticServerHitResult&inout ServerHit)
    {
        APawn Shooter = Cast<APawn>(ServerHit.ProjectileData.InstigatorData.GetInstigator());
        APawn Victim = Cast<APawn>(ServerHit.HitResult.GetActor());
        if (Shooter == nullptr || Victim == nullptr || !IsHere(Shooter.GetWorld()))
            return;
        int32 Index = LiveFighter(Shooter.GetController());
        int32 Target = LiveFighter(Victim.GetController());
        if (Index < 0 || Target < 0 || Index == Target || State().Fighters[Index].Arena != State().Fighters[Target].Arena)
            return;
        FTFDuelsStats& Stats = StatsOf(Index);
        // Bullets fired just before the duel went live were not counted as shots.
        Stats.Hits = FMath::Min(Stats.Hits + 1, Stats.Shots);
        FTFDuelsStats& Now = State().Fighters[Index].Now;
        Now.Hits = FMath::Min(Now.Hits + 1, Now.Shots);
    }

    //@HookPostfix(UHealthComponent::OnTakeDamageEvent_Server)
    void AfterDamage(UHealthComponent __instance, const FDiscoveryDamageTakenData&inout DamageTaken)
    {
        APawn Victim = Cast<APawn>(__instance.GetOwner());
        if (Victim == nullptr || !IsHere(Victim.GetWorld()))
            return;
        float64 Damage = float64(DamageTaken.GetActualDamage());
        AController Attacker = InstigatorUtilities::GetController(DamageTaken.InstigatorData);
        int32 A = Attacker == nullptr ? -1 : IndexOf(Attacker);
        int32 V = IndexOf(Victim.GetController());
        if (Damage <= 0.0 || A < 0 || V < 0 || A == V)
            return;
        AddDamage(StatsOf(A), StatsOf(V), Damage, DamageTaken.AffectedBoneName == n"Head");
        AddDamage(State().Fighters[A].Now, State().Fighters[V].Now, Damage, DamageTaken.AffectedBoneName == n"Head");
        TFDuelsMods::AfterHit(A, Victim, Damage);
    }

    // DamageTaken.IsHeadshot() leaves out guns without a headshot bonus, so this goes by the bone.
    void AddDamage(FTFDuelsStats&inout Dealer, FTFDuelsStats&inout Victim, float64 Damage, bool bHead)
    {
        Dealer.DamageDealt += Damage;
        Dealer.DamageEvents++;
        if (bHead)
            Dealer.Headshots++;
        Victim.DamageTaken += Damage;
    }

    void Decide(int32 Winner, int32 Loser)
    {
        UTFDuelsCoreState Match = State();
        CountResult(Winner, Loser);
        if (Winner >= 0 && Loser >= 0)
        {
            SendSummaries(Winner, Loser);
            Match.Fighters[Winner].LastOpponent = Match.Fighters[Loser].Controller;
            Match.Fighters[Loser].LastOpponent = Match.Fighters[Winner].Controller;
        }
        if (Winner >= 0)
        {
            Match.Fighters[Winner].Outcome = 1;
            Say(Match.Fighters[Winner].Controller.Get(), "YOU WON", 2.0);
        }
        if (Loser >= 0)
        {
            Match.Fighters[Loser].Outcome = 2;
            Say(Match.Fighters[Loser].Controller.Get(), "YOU LOST", 2.0);
        }
    }

    float64 HealthShare(const AController Controller)
    {
        UHealthComponent Health = UHealthComponent::Get(Controller.GetControlledPawn(), NAME_None);
        return Health == nullptr ? 0.0 : float64(Health.GetHealth()) / FMath::Max(1.0, float64(Health.GetMaxHealth()));
    }

    void UpdatePlayers(ADiscoveryGameState GameState)
    {
        UTFDuelsCoreState Match = State();
        TArray<AController> Present;
        for (AController Controller : GameState.Players)
        {
            ADiscoveryPlayerState Player = PlayerOf(Controller);
            if (Player == nullptr || Player.Squad == nullptr || Player.Squad.ParticipationType != ESquadParticipationType::Playing)
                continue;
            AAIBotController Bot = Cast<AAIBotController>(Controller);
            if (Bot != nullptr && (Bot.StateModel == nullptr || Bot.StateModel.bDestroyRequestExecuted))
                continue;
            // Bots only count while somebody fights them.
            if (!IsTestBot(Controller) || TFDuelsSets::SetOf(Controller) >= 0)
                Present.Add(Controller);
        }

        for (int32 Index = Match.Fighters.Num() - 1; Index >= 0; Index--)
        {
            AController Controller = Match.Fighters[Index].Controller.Get();
            bool bStays = Controller != nullptr && Present.Contains(Controller);
            if (bStays)
                continue;
            if (Match.bRunning && Match.Fighters[Index].Outcome == 0)
            {
                int32 Opponent = OpponentOf(Index);
                if (Opponent >= 0 && Match.Fighters[Opponent].Outcome == 0)
                    Decide(Opponent, -1);
            }
            if (Match.Fighters[Index].Link.Get() != nullptr)
                Match.Fighters[Index].Link.Get().DestroyActor();
            Match.Fighters.RemoveAt(Index);
        }
        for (AController Controller : Present)
        {
            int32 Known = IndexOf(Controller);
            if (Known >= 0)
            {
                // Only there once the login is complete.
                if (Match.Fighters[Known].Account.IsEmpty() && !PlayerOf(Controller).IsABot())
                {
                    Match.Fighters[Known].Account = PersistenceHelper::GetPlayerNetIdString(PlayerOf(Controller));
                    Match.Fighters[Known].bRecordChanged = !Match.Fighters[Known].Account.IsEmpty();
                }
                continue;
            }
            FTFDuelsFighter Fighter;
            Fighter.Controller = Controller;
            Fighter.Arena = Match.bRunning ? FMath::Min(Match.Duels, ArenaCount - 1) : -1;
            Fighter.Gear = RandomGear();
            int32 Pair = TFDuelsSets::SetOf(Controller);
            if (Pair >= 0)
            {
                Fighter.Outcome = 5;
                Fighter.Arena = Match.Sets[Pair].Arena;
            }
            Match.Fighters.Add(Fighter);
        }
    }

    void UpdateMatch(ADiscoveryGameState GameState)
    {
        UTFDuelsCoreState Match = State();
        FString WorldName = GameState.GetWorld().GetPathName();
        WorldName += GameState.GetName().ToString();
        if (Match.WorldName != WorldName)
        {
            Match.WorldName = WorldName;
            Match.Fighters.Empty();
            Match.Sets.Empty();
            Match.Plans.Empty();
            Match.Duels = 0;
            Match.Round = 0;
            Match.bRunning = false;
        }
        TFDuelsRecords::Load();
        TFDuelsRecords::Save();
        TFDuelsSets::UpdateBots(GameState);
        UpdatePlayers(GameState);
        TFDuelsSets::UpdateAlone();
        TFDuelsSets::UpdatePlans();
        if (Match.Fighters.Num() == 0)
        {
            Match.bRunning = false;
            return;
        }

        AAmortizedRespawnSystem Respawns = DiscoveryGAF::GetInstance().GetAmortizedRespawnSystem();
        float64 Now = Gameplay::GetTimeSeconds();
        if (Match.bRunning)
        {
            bool bTimeUp = Now >= Match.LiveAt + DuelSeconds;
            for (int32 Index = 0; Index < Match.Fighters.Num(); Index++)
            {
                FTFDuelsFighter& Fighter = Match.Fighters[Index];
                AController Controller = Fighter.Controller.Get();
                if (Fighter.bWatching)
                {
                    UpdateWatching(Index);
                    continue;
                }
                if (Fighter.bNeedsSpawn || Respawns.HasRequestForPlayer(Controller))
                    continue;
                ADiscoveryCharacter Character = Cast<ADiscoveryCharacter>(Controller.GetControlledPawn());
                bool bDown = !IsPawnAlive(Controller) || Character.GetActorLocation().Z < FallHeight;
                if (!bDown)
                {
                    Fighter.bAppeared = true;
                    TFDuelsMods::Update(Index, Character);
                    if (!Character.bInfiniteAmmo)
                    {
                        Character.bInfiniteAmmo = true;
                        Character.FlushNetDormancy();
                        Character.ForceNetUpdate();
                    }
                    continue;
                }
                Fighter.bNeedsSpawn = true;
                if (!IsLive(Index) || !Fighter.bAppeared)
                    continue;
                if (Fighter.Outcome == 0)
                    Decide(OpponentOf(Index), Index);
                else
                    TFDuelsSets::Decide(OpponentOf(Index), Index);
            }
            TFDuelsSets::Update();
            if (bTimeUp)
            {
                for (int32 Index = 0; Index < Match.Fighters.Num(); Index++)
                {
                    int32 Opponent = OpponentOf(Index);
                    if (Match.Fighters[Index].Outcome != 0 || Opponent < 0)
                        continue;
                    if (!Match.Fighters[Index].bAppeared || !Match.Fighters[Opponent].bAppeared)
                    {
                        Match.Fighters[Index].Outcome = 3;
                        Match.Fighters[Opponent].Outcome = 3;
                        continue;
                    }
                    bool bWins = HealthShare(Match.Fighters[Index].Controller.Get()) >= HealthShare(Match.Fighters[Opponent].Controller.Get());
                    Decide(bWins ? Index : Opponent, bWins ? Opponent : Index);
                }
            }

            bool bDecided = true;
            for (int32 Index = 0; Index < Match.Fighters.Num(); Index++)
            {
                if (Match.Fighters[Index].Outcome != 0)
                    continue;
                // A duel without an opponent would never end.
                if (OpponentOf(Index) < 0)
                    Match.Fighters[Index].Outcome = 3;
                else
                    bDecided = false;
            }
            // Without any duel there is nothing to finish until somebody else joins.
            if (bDecided && (Match.Duels > 0 || CountReady() > 1))
            {
                FinishRound();
                // Agreed challenges start now: the next round begins in this same moment.
                TFDuelsSets::UpdatePlans();
            }
        }
        if (!Match.bRunning)
            StartRound();

        for (FTFDuelsFighter& Fighter : Match.Fighters)
        {
            if (Fighter.bNeedsSpawn && !Fighter.bWatching)
                Spawn(Fighter);
            UpdateLink(Fighter);
        }
    }

    // Replaces the Development mode's own loop, which puts everybody at the first spawn point.
    //@HookPrefix(UDevelopmentGameplayState::Tick)
    bool BeforeGameplayTick(ADiscoveryGameState ___GameState, ADiscoveryGameMode ___GameMode)
    {
        if (___GameState == nullptr || !IsHere(___GameState.GetWorld()))
            return true;
        // No killcam and no revive statues: they would hold up the respawn.
        if (___GameMode != nullptr && ___GameMode.GameModeSettings != nullptr)
        {
            ___GameMode.GameModeSettings.bUseKillcam = false;
            ___GameMode.GameModeSettings.bEnableRespawnStatues = false;
            // Players who join late would first be sent to the loadout screen.
            ___GameMode.GameModeSettings.bExecuteBackfillFlowIfGameIsInProgress = false;
        }
        UpdateMatch(___GameState);
        return false;
    }

    // Would respawn the player on its own, in the middle of the death it is called from.
    //@HookPrefix(UDevelopmentGameplayState::HandleKillCamEnded)
    bool BeforeKillCamEnded(ADiscoveryGameState ___GameState)
    {
        return ___GameState == nullptr || !IsHere(___GameState.GetWorld());
    }

    // ---- Damage ----

    // Health only comes from damage dealt.
    //@HookPostfix(UHealthComponent::IsHealthRegenerationBlocked)
    void AfterIsHealthRegenerationBlocked(const UHealthComponent __instance, bool&inout __result)
    {
        if (!__result && IsHere(__instance.GetWorld()) && Cast<ADiscoveryCharacter>(__instance.GetOwner()) != nullptr)
            __result = true;
    }

    // The game kills the character of a player who leaves, which BeforeApplyDamage stops outside
    // a running duel: the body then stood there for good. Take it away before that instead.
    //@HookPrefix(ADiscoveryGameMode::OnLogout)
    void BeforeLogout(ADiscoveryGameMode __instance, AController Controller)
    {
        if (Controller == nullptr || !IsHere(__instance.GetWorld()) || __instance.GetWorld().IsTearingDown())
            return;
        ADiscoveryPlayerState Player = PlayerOf(Controller);
        APawn Body = Controller.GetControlledPawn();
        if (Body == nullptr && Player != nullptr)
            Body = Player.GetDiscoveryCharacter();
        if (Body == nullptr)
            return;
        if (Controller.GetControlledPawn() != nullptr)
            Controller.UnPossess();
        Body.DestroyActor();
    }

    // The game remembers a player's body for when they come back. BeforeLogout deleted it, so
    // forget it here, or the player gets the deleted body back and never finishes loading.
    //@HookPrefix(UPawnManagerComponent::HandlePlayerConnection)
    void BeforeReconnect(UPawnManagerComponent __instance, AController Controller, TMap<APlayerState, FControllerPawnData>&inout ___PawnMappings)
    {
        if (Controller == nullptr || !IsHere(__instance.GetWorld()))
            return;
        APlayerState Player = Controller.GetPlayerState();
        if (Player == nullptr || !___PawnMappings.Contains(Player))
            return;
        bool bDeleted = false;
        for (TMapIterator<FGameplayTag, UManagedPawnComponent>& Entry : ___PawnMappings[Player].Pawns)
        {
            UManagedPawnComponent Managed = Entry.GetValue();
            if (!System::IsValid(Managed) || !System::IsValid(Managed.GetPawn()))
                bDeleted = true;
        }
        if (bDeleted)
        {
            ___PawnMappings.Remove(Player);
            Log("[TFDuels] A player came back, giving them a new body.");
        }
    }

    // The game protects everybody for about 3 seconds after they spawn. The countdown is 2 seconds,
    // so the first hits of a duel would do nothing. BeforeApplyDamage covers the countdown.
    //@HookPrefix(ADiscoveryGameMode::ApplySpawnInvulnerability)
    bool BeforeSpawnInvulnerability(ADiscoveryCharacter Character)
    {
        return Character == nullptr || !IsHere(Character.GetWorld());
    }

    // Players can only hurt themselves and their current opponent, and only while the duel is on.
    //@HookPrefix(UHealthComponent::ApplyDamage)
    bool BeforeApplyDamage(UHealthComponent __instance, FDiscoveryDamageTakenData&inout DamageTaken)
    {
        ADiscoveryCharacter Victim = Cast<ADiscoveryCharacter>(__instance.GetOwner());
        if (Victim == nullptr || !IsHere(Victim.GetWorld()))
            return true;
        // Nothing hurts while resting.
        int32 V = IndexOf(Victim.GetController());
        if (V >= 0 && State().Fighters[V].Outcome == 4)
            return false;
        AController Attacker = InstigatorUtilities::GetController(DamageTaken.InstigatorData);
        if (Attacker == nullptr)
            return true;
        int32 A = IndexOf(Attacker);
        UTFDuelsCoreState Match = State();
        if (A < 0 || V < 0 || !IsLive(A) || !IsLive(V) || Match.Fighters[A].Arena != Match.Fighters[V].Arena)
            return false;
        // Their own explosions still hurt.
        return A == V || (Match.Fighters[V].Mods & TFDuelsMods::Heads) == 0 || DamageTaken.AffectedBoneName == n"Head";
    }
}

// ---- Arena board (hold Tab) ----

// Carries the standings from the server to every player. One line per player:
// arena, player id, outcome (see FTFDuelsFighter), name, wins, losses, streak, best streak,
// accuracy %, headshot %, damage dealt, damage taken, fastest win in tenths of a second and
// highest arena, ping in ms, packet loss in tenths of a percent, what they play with (see
// FTFDuelsFighter::Device), separated by tabs.
// -1 = nothing to show yet.
class ATFDuelsStandings : AActor
{
    UPROPERTY(Replicated, BlueprintReadWrite, EditAnywhere)
    FString Rows;
    // How many times a second the server updates the game. 30 is full speed.
    UPROPERTY(Replicated, BlueprintReadWrite, EditAnywhere)
    int32 ServerRate = -1;
    // The all-time top ten: name, wins, losses, accuracy %, best streak.
    UPROPERTY(Replicated, BlueprintReadWrite, EditAnywhere)
    FString Leaders;

    default
    {
        SetbReplicates(Value: true);
        SetbAlwaysRelevant(true);
        SetbReplicateMovement(false);
    }
}

// Layout: Assets/WBP_ArenaBoard, made by make_board.py. How it looks at first is in TFDuelsLooks.as,
// what all screens share in TFDuelsKit.as.
// Must not have fields of its own.
class UTFDuelsBoardWidget : UTFDuelsWidget
{
    // Tenths of a percent as "0.4%".
    FString Share(int32 Tenths)
    {
        if (Tenths <= 0)
            return Number(Tenths, "%");
        int32 Whole = FMath::FloorToInt(float64(Tenths) * 0.1);
        return Number(Whole) + "." + Number(Tenths - Whole * 10) + "%";
    }

    // Yellow and red start where the game's own connection warnings do.
    FString Health(float64 Value, float64 Medium, float64 High, const FString&in Good)
    {
        if (Value > High)
            return "R100";
        return Value > Medium ? FString("Y100") : Good;
    }

    // Your own connection, as measured by your game. Losses are shares (0.02 = 2%), the rest ms.
    void FillNetwork(float64 Ping, float64 LossIn, float64 LossOut, float64 Jitter, int32 ServerRate)
    {
        const UNetHealthSettings Limits = UNetHealthSettings.GetDefaultObject();
        FString Good = "W100";
        Put("NetValue1", Number(FMath::RoundToInt(Ping), " MS"), Health(Ping, Limits.Ping_Medium, Limits.Ping_High, Good));
        Put("NetValue2", Share(FMath::RoundToInt(LossIn * 1000.0)), Health(LossIn, Limits.PacketLossThreshold_Medium, Limits.PacketLossThreshold_High, Good));
        Put("NetValue3", Share(FMath::RoundToInt(LossOut * 1000.0)), Health(LossOut, Limits.PacketLossThreshold_Medium, Limits.PacketLossThreshold_High, Good));
        Put("NetValue4", Number(FMath::RoundToInt(Jitter), " MS"), Health(Jitter, Limits.Jitter_Medium, Limits.Jitter_High, Good));
        // Full speed is 30 updates a second.
        Put("NetValue5", Number(ServerRate, "/S"), ServerRate < 0 ? Good : Health(30.0 - float64(ServerRate), 3.0, 10.0, Good));
    }

    void Fill(const FString&in Rows, int32 MyId, const FString&in MyName)
    {
        TArray<FString> Lines;
        Rows.ParseIntoArray(Lines, "\n", true);
        int32 Mine = -1;
        for (int32 Index = 0; Index < Lines.Num(); Index++)
        {
            TArray<FString> Cells;
            Lines[Index].ParseIntoArray(Cells, "\t", true);
            if (Cells.Num() >= 16 && String::Conv_StringToInt(Cells[1]) == MyId && Cells[3] == MyName)
                Mine = Index;
        }
        FillArenas(Lines, Mine);
        FillStats(Lines, Mine);
    }

    // Left half: who fights whom, like the game's own scoreboard: a number block and a dark row.
    void FillArenas(const TArray<FString>&in Lines, int32 Mine)
    {
        TArray<int32> Players;
        Players.SetNum(24);
        TArray<int32> Used;
        Used.SetNum(12);
        FString Waiting;
        FString Resting;
        for (int32 Index = 0; Index < Lines.Num(); Index++)
        {
            TArray<FString> Cells;
            Lines[Index].ParseIntoArray(Cells, "\t", true);
            if (Cells.Num() < 16)
                continue;
            int32 Arena = String::Conv_StringToInt(Cells[0]);
            if (String::Conv_StringToInt(Cells[2]) == 4)
            {
                Resting += (Resting.IsEmpty() ? "" : ",  ") + Cells[3];
                continue;
            }
            if (String::Conv_StringToInt(Cells[2]) == 3 || Arena < 0 || Arena >= 12 || Used[Arena] >= 2)
            {
                Waiting += (Waiting.IsEmpty() ? "" : ",  ") + Cells[3];
                continue;
            }
            Players[Arena * 2 + Used[Arena]] = Index;
            Used[Arena]++;
        }
        bool bAny = false;
        for (int32 Arena = 0; Arena < 12; Arena++)
        {
            FString Row = Number(Arena + 1);
            ShowPart("Row" + Row, Used[Arena] > 0);
            if (Used[Arena] == 0)
                continue;
            bAny = true;
            bool bMine = false;
            for (int32 Side = 0; Side < 2; Side++)
            {
                FString Place = Side == 0 ? "Left" : "Right";
                FString Name = "-";
                int32 Outcome = 0;
                bool bMe = false;
                if (Side < Used[Arena])
                {
                    TArray<FString> Cells;
                    Lines[Players[Arena * 2 + Side]].ParseIntoArray(Cells, "\t", true);
                    Name = Cells[3];
                    Outcome = String::Conv_StringToInt(Cells[2]);
                    bMe = Players[Arena * 2 + Side] == Mine;
                    bMine = bMine || bMe;
                }
                Put(Place + Row, Name, bMe ? "Y100" : (Outcome == 2 ? "W50" : "W100"));
                Put(Place + "Result" + Row, Outcome == 1 ? "WON" : (Outcome == 2 ? "LOST" : ""), Outcome == 1 ? "Y100" : "W50");
            }
            Paint("Digit" + Row + "Back", bMine ? "Y100" : "W10");
            Paint("Fight" + Row + "Back", bMine ? "W10" : "W5", bMine ? "Y100" : "");
            Tint("Number" + Row, bMine ? "K100" : "W100");
        }
        ShowPart("NoArenas", !bAny);
        ShowPart("RestingLine", !Resting.IsEmpty());
        Put("RestingNames", Resting);
        ShowPart("WaitingLine", !Waiting.IsEmpty());
        Put("WaitingNames", Waiting);
    }

    // Right half: your own numbers, and a table of everybody with the most wins on top.
    void FillStats(const TArray<FString>&in Lines, int32 Mine)
    {
        TArray<int32> My;
        My.SetNum(14);
        for (int32 Cell = 0; Cell < 14; Cell++)
            My[Cell] = Cell == 4 || Cell == 5 || Cell == 7 || Cell == 10 || Cell == 11 ? 0 : -1;
        TArray<int32> Order;
        TArray<int32> Wins;
        for (int32 Index = 0; Index < Lines.Num(); Index++)
        {
            TArray<FString> Cells;
            Lines[Index].ParseIntoArray(Cells, "\t", true);
            if (Cells.Num() < 16)
                continue;
            int32 Won = String::Conv_StringToInt(Cells[4]);
            int32 Place = 0;
            while (Place < Order.Num() && Wins[Place] >= Won)
                Place++;
            Order.Insert(Index, Place);
            Wins.Insert(Won, Place);
            if (Index == Mine)
            {
                for (int32 Cell = 4; Cell < 14; Cell++)
                    My[Cell] = String::Conv_StringToInt(Cells[Cell]);
            }
        }

        int32 Duels = My[4] + My[5];
        FString Fastest = "-";
        if (My[12] >= 0)
        {
            int32 Whole = FMath::FloorToInt(float64(My[12]) * 0.1);
            Fastest = Number(Whole) + "." + Number(My[12] - Whole * 10) + " S";
        }
        Put("TileValue1", Duels > 0 ? Number(FMath::RoundToInt(float64(My[4]) * 100.0 / float64(Duels)), "%") : FString("-"));
        Put("TileValue2", Number(My[7]));
        Put("TileValue3", Fastest);
        Put("TileValue4", Number(My[13]));
        Put("TileValue5", Number(My[8], "%"));
        Put("TileValue6", Number(My[9], "%"));
        Put("TileValue7", Number(My[10]));
        Put("TileValue8", Number(My[11]));

        const UNetHealthSettings Limits = UNetHealthSettings.GetDefaultObject();
        // Twelve fit. Always keep yourself on the list.
        if (Order.Num() > 12 && Order.FindIndex(Mine) >= 12)
            Order[11] = Mine;
        for (int32 Place = 0; Place < 12; Place++)
        {
            FString Row = "Player" + Number(Place + 1);
            ShowPart(Row, Place < Order.Num());
            if (Place >= Order.Num())
                continue;
            TArray<FString> Cells;
            Lines[Order[Place]].ParseIntoArray(Cells, "\t", true);
            bool bMe = Order[Place] == Mine;
            FString Color = bMe ? "Y100" : "W90";
            Paint(Row + "Back", bMe ? "W10" : "W5");
            Put(Row + "Cell1", Cells[3], Color);
            Put(Row + "Cell2", Cells[4], Color);
            Put(Row + "Cell3", Cells[5], Color);
            Put(Row + "Cell4", Cells[6], Color);
            Put(Row + "Cell5", Number(String::Conv_StringToInt(Cells[8]), "%"), Color);
            Put(Row + "Cell6", Number(String::Conv_StringToInt(Cells[9]), "%"), Color);
            Put(Row + "Cell7", Cells[10], Color);
            int32 Ping = String::Conv_StringToInt(Cells[14]);
            int32 Loss = String::Conv_StringToInt(Cells[15]);
            Put(Row + "Cell8", Number(Ping), Health(Ping, Limits.Ping_Medium, Limits.Ping_High, Color));
            Put(Row + "Cell9", Share(Loss), Health(float64(Loss) * 0.001, Limits.PacketLossThreshold_Medium, Limits.PacketLossThreshold_High, Color));
            FString Device = Cells.Num() < 17 ? FString("") : TFDuelsCore::DeviceName(String::Conv_StringToInt(Cells[16]));
            Put(Row + "Cell10", Device.IsEmpty() ? FString("-") : Device, Color);
        }
    }
}

class UTFDuelsBoardSubsystem : UScriptWorldSubsystem
{
    private UClass BoardClass;
    private UTFDuelsBoardWidget Board;
    private ATFDuelsStandings Standings;
    private FString Shown;
    private bool bOnScreen = false;
    private float NextNetwork = 0.0f;
    bool bWanted = false;

    UFUNCTION(BlueprintOverride, NotBlueprintCallable)
    bool ShouldCreateSubsystem(UObject SubsystemOuter) const
    {
        UWorld World = Cast<UWorld>(SubsystemOuter);
        return World != nullptr && World.IsGameWorld() && World.GetNetMode() != ENetMode::NM_DedicatedServer;
    }

    UFUNCTION(BlueprintOverride, NotBlueprintCallable)
    void Tick(float DeltaTime)
    {
        if (!bWanted)
        {
            if (bOnScreen && System::IsValid(Board))
                Board.RemoveFromParent();
            bOnScreen = false;
            return;
        }
        if (BoardClass == nullptr)
            BoardClass = FSoftClassPath("/TFDuels/WBP_ArenaBoard.WBP_ArenaBoard_C").TryLoadClass();
        APlayerController Local = Gameplay::GetPlayerController(0);
        if (BoardClass == nullptr || !System::IsValid(Local) || Local.GetPlayerState() == nullptr)
            return;
        if (!System::IsValid(Standings))
        {
            TArray<ATFDuelsStandings> Found;
            GetAllActorsOfClass(Found);
            if (Found.Num() == 0)
                return;
            Standings = Found[0];
        }
        if (!System::IsValid(Board))
        {
            Board = Cast<UTFDuelsBoardWidget>(WidgetBlueprint::CreateWidget(BoardClass, Local));
            if (Board != nullptr)
                Board.Dress("WBP_ArenaBoard");
            bOnScreen = false;
        }
        if (!System::IsValid(Board))
            return;
        if (!bOnScreen || Shown != Standings.Rows)
        {
            Shown = Standings.Rows;
            Board.Fill(Shown, Local.GetPlayerState().GetPlayerId(), Local.GetPlayerState().GetPlayerName());
        }
        NextNetwork -= DeltaTime;
        if (!bOnScreen || NextNetwork <= 0.0f)
        {
            NextNetwork = 0.5f;
            APawn Body = Local.GetControlledPawn();
            float64 Jitter = Body == nullptr ? -1.0 : FMath::Max(float64(UEmbarkUtils::GetIncomingConnectionJitter(Body)), float64(UEmbarkUtils::GetOutgoingConnectionJitter(Body)));
            Board.FillNetwork(float64(Local.GetPlayerState().GetPingInMilliseconds()),
                Body == nullptr ? -1.0 : float64(UEmbarkUtils::GetIncomingPacketLossAverage(Body)),
                Body == nullptr ? -1.0 : float64(UEmbarkUtils::GetOutgoingPacketLossAverage(Body)),
                Jitter, Standings.ServerRate);
        }
        if (!bOnScreen)
        {
            Board.AddToViewport(100);
            bOnScreen = true;
        }
    }
}

namespace TFDuelsBoard
{
    void AddCell(FString&inout Rows, int32 Value)
    {
        Rows += "\t";
        Rows.Append(Value);
    }

    // Safe to put in a cell.
    FString CleanName(const ADiscoveryPlayerState Player)
    {
        FString Name = Player == nullptr ? "" : Player.GetPlayerName().Replace("\t", " ").Replace("\n", " ");
        return Name.IsEmpty() ? "?" : Name;
    }

    int32 Percent(int32 Part, int32 Whole)
    {
        return Whole <= 0 ? -1 : FMath::RoundToInt(float64(Part) * 100.0 / float64(Whole));
    }

    void MeasureNetwork(FTFDuelsFighter&inout Fighter)
    {
        Fighter.Ping = -1;
        Fighter.Loss = -1;
        APlayerController Player = Cast<APlayerController>(Fighter.Controller.Get());
        if (Player == nullptr || Player.GetPlayerState() == nullptr)
            return;
        Fighter.Ping = FMath::RoundToInt(Player.GetPlayerState().GetPingInMilliseconds());
        APawn Body = Player.GetControlledPawn();
        if (Body != nullptr)
            Fighter.Loss = FMath::RoundToInt(1000.0 * FMath::Max(float64(UEmbarkUtils::GetIncomingPacketLossAverage(Body)), float64(UEmbarkUtils::GetOutgoingPacketLossAverage(Body))));
    }

    // Server: keep the standings up to date.
    //@HookPostfix(UDevelopmentGameplayState::Tick)
    void AfterGameplayTick(ADiscoveryGameState ___GameState)
    {
        if (___GameState == nullptr || !TFDuelsCore::IsHere(___GameState.GetWorld()))
            return;
        // A few times a second is plenty for a scoreboard.
        UTFDuelsCoreState Match = TFDuelsCore::State();
        float64 Now = Gameplay::GetTimeSeconds();
        Match.Ticks++;
        if (Now < Match.NextBoard && Match.NextBoard - Now < 1.0)
            return;
        Match.NextBoard = Now + 0.25;
        int32 Rate = -1;
        // The second check is for a new match, where time starts again at zero.
        if (Now >= Match.NextNetwork || Match.NextNetwork - Now > 2.0)
        {
            float64 Passed = Now - Match.NextNetwork + 1.0;
            if (Passed >= 0.5 && Passed < 3.0)
                Rate = FMath::RoundToInt(float64(Match.Ticks) / Passed);
            Match.Ticks = 0;
            Match.NextNetwork = Now + 1.0;
            for (FTFDuelsFighter& Fighter : Match.Fighters)
                MeasureNetwork(Fighter);
        }
        FString Rows;
        for (int32 Index = 0; Index < Match.Fighters.Num(); Index++)
        {
            FTFDuelsFighter& Fighter = Match.Fighters[Index];
            ADiscoveryPlayerState Player = TFDuelsCore::PlayerOf(Fighter.Controller.Get());
            if (Player == nullptr)
                continue;
            FTFDuelsStats& Stats = TFDuelsCore::StatsOf(Index);
            Rows.Append(Fighter.Arena);
            AddCell(Rows, Player.GetPlayerId());
            AddCell(Rows, Fighter.Outcome);
            Rows += "\t" + CleanName(Player);
            AddCell(Rows, Stats.Wins);
            AddCell(Rows, Stats.Losses);
            AddCell(Rows, Stats.Streak);
            AddCell(Rows, Stats.BestStreak);
            AddCell(Rows, Percent(Stats.Hits, Stats.Shots));
            AddCell(Rows, Percent(Stats.Headshots, Stats.DamageEvents));
            AddCell(Rows, FMath::RoundToInt(Stats.DamageDealt));
            AddCell(Rows, FMath::RoundToInt(Stats.DamageTaken));
            AddCell(Rows, Stats.FastestWin > 0.0 ? FMath::RoundToInt(Stats.FastestWin * 10.0) : -1);
            AddCell(Rows, Stats.HighestArena > 0 ? Stats.HighestArena : -1);
            AddCell(Rows, Fighter.Ping);
            AddCell(Rows, Fighter.Loss);
            AddCell(Rows, Fighter.Device);
            Rows += "\n";
        }
        TArray<ATFDuelsStandings> Found;
        GetAllActorsOfClass(Found);
        ATFDuelsStandings Standings = Found.Num() > 0 ? Found[0] : SpawnActor(ATFDuelsStandings, FVector::ZeroVector, FRotator::ZeroRotator);
        if (Standings == nullptr)
            return;
        if (Rate >= 0 && Standings.ServerRate != Rate)
        {
            Standings.ServerRate = Rate;
            Standings.ForceNetUpdate();
        }
        const FString& Leaders = TFDuelsRecords::Leaders();
        if (Standings.Leaders != Leaders)
        {
            Standings.Leaders = Leaders;
            Standings.ForceNetUpdate();
        }
        if (Standings.Rows == Rows)
            return;
        Standings.Rows = Rows;
        Standings.ForceNetUpdate();
    }

    bool SetWanted(const UObject Screen, bool bWanted)
    {
        if (Screen == nullptr || !TFDuelsCore::IsHere(Screen.GetWorld()))
            return true;
        UTFDuelsBoardSubsystem Subsystem = UTFDuelsBoardSubsystem::Get();
        if (Subsystem != nullptr)
            Subsystem.bWanted = bWanted;
        return false;
    }

    // Tab pressed and released: our board instead of the game's team list.
    //@HookPrefix(UDiscoveryGameplayLoopScreen::OnShowScoreOverlay)
    bool BeforeShowScores(UDiscoveryGameplayLoopScreen __instance)
    {
        return SetWanted(__instance, true);
    }

    //@HookPrefix(UDiscoveryGameplayLoopScreen::OnHideScoreOverlay)
    bool BeforeHideScores(UDiscoveryGameplayLoopScreen __instance)
    {
        return SetWanted(__instance, false);
    }

    // The team money list in the corner says nothing here.
    //@HookPostfix(UDiscoveryGameplayLoopScreen::UpdateScoreboard)
    void AfterUpdateScoreboard(UDiscoveryGameplayLoopScreen __instance)
    {
        HideTeamList(__instance);
    }

    //@HookPostfix(UDiscoveryGameplayLoopScreen::ApplyHUDVisibility)
    void AfterApplyHUDVisibility(UDiscoveryGameplayLoopScreen __instance)
    {
        HideTeamList(__instance);
    }

    void HideTeamList(UDiscoveryGameplayLoopScreen Screen)
    {
        if (!TFDuelsCore::IsHere(Screen.GetWorld()))
            return;
        if (Screen.Scoreboard != nullptr)
            Screen.Scoreboard.SetVisibility(ESlateVisibility::Collapsed);
        if (Screen.RetainerBoxScoreboard != nullptr)
            Screen.RetainerBoxScoreboard.SetVisibility(ESlateVisibility::Collapsed);
    }
}
