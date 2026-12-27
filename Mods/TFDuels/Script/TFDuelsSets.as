// Private pairs beside the ladder: somebody against the practice bot, or two players in a
// challenge. Each pair has an arena of its own, counted from the last one down, and its own rounds.

struct FTFDuelsSet
{
    TWeakObjectPtr<AController> A;
    // The other player, or the bot. The bot arrives a moment later.
    TWeakObjectPtr<AController> B;
    bool bBot = false;
    // Somebody alone in the ladder. Ends by itself when a second player is there.
    bool bAuto = false;
    int32 Arena = -1;
    int32 Round = 0;
    bool bRunning = false;
    float64 LiveAt = 0.0;
    int32 WinsA = 0;
    int32 WinsB = 0;
    // Came from resting, so goes back there.
    bool bRestA = false;
    bool bRestB = false;
    FTFDuelsStrafe Strafe;
    // A challenge begins with both choosing modifiers, until both are ready or the time is up.
    bool bSetup = false;
    int32 Setup = 0;
    float64 SetupUntil = 0.0;
    bool bReadyA = false;
    bool bReadyB = false;
    int32 WinsNeeded = 5;
}

// Two players who agreed on a challenge while one of them was still in a duel.
struct FTFDuelsPlan
{
    TWeakObjectPtr<AController> A;
    TWeakObjectPtr<AController> B;
}

namespace TFDuelsSets
{
    const float64 SetupSeconds = 30.0;
    const float64 AgainSeconds = 8.0;
    // Each bot costs the server about as much as a player.
    const int32 MaxBots = 6;
    const float64 ChallengeSeconds = 12.0;
    // Every gun but the CL-40.
    const int32 NoLauncher = 8388095;

    int32 SetOf(const AController Controller)
    {
        if (Controller == nullptr)
            return -1;
        UTFDuelsCoreState Match = TFDuelsCore::State();
        for (int32 Index = 0; Index < Match.Sets.Num(); Index++)
        {
            if (Match.Sets[Index].A.Get() == Controller || Match.Sets[Index].B.Get() == Controller)
                return Index;
        }
        return -1;
    }

    bool IsWithBot(const AController Controller)
    {
        int32 Index = SetOf(Controller);
        return Index >= 0 && TFDuelsCore::State().Sets[Index].bBot;
    }

    int32 CountBots()
    {
        int32 Bots = 0;
        for (FTFDuelsSet& Pair : TFDuelsCore::State().Sets)
        {
            if (Pair.bBot)
                Bots++;
        }
        return Bots;
    }

    int32 FreeArena()
    {
        UTFDuelsCoreState Match = TFDuelsCore::State();
        for (int32 Arena = TFDuelsCore::ArenaCount - 1; Arena >= Match.Duels; Arena--)
        {
            bool bUsed = false;
            for (FTFDuelsSet& Pair : Match.Sets)
                bUsed = bUsed || Pair.Arena == Arena;
            if (!bUsed)
                return Arena;
        }
        return -1;
    }

    void Join(int32 Fighter, int32 Arena)
    {
        FTFDuelsFighter& Player = TFDuelsCore::State().Fighters[Fighter];
        TFDuelsCore::StopWatching(Player);
        Player.Outcome = 5;
        Player.Arena = Arena;
        Player.bNeedsSpawn = true;
        Player.bAppeared = false;
        Player.bRematch = false;
        Player.LastOpponent = nullptr;
        Player.Mods = 0;
        Player.AgainWith = nullptr;
        Player.bAgain = false;
    }

    // Opposite each other while they choose.
    void FaceEachOther(int32 One, int32 Two)
    {
        TFDuelsCore::State().Fighters[One].Side = 0;
        TFDuelsCore::State().Fighters[Two].Side = 1;
    }

    bool Begin(AController A, AController B, bool bAuto)
    {
        UTFDuelsCoreState Match = TFDuelsCore::State();
        int32 One = TFDuelsCore::IndexOf(A);
        int32 Two = B == nullptr ? -1 : TFDuelsCore::IndexOf(B);
        int32 Arena = FreeArena();
        if (One < 0 || Arena < 0 || (B != nullptr && Two < 0))
            return false;
        FTFDuelsSet Pair;
        Pair.A = A;
        Pair.B = B;
        Pair.bBot = B == nullptr;
        Pair.bAuto = bAuto;
        Pair.Arena = Arena;
        Pair.bRestA = Match.Fighters[One].Outcome == 4;
        Pair.bRestB = Two >= 0 && Match.Fighters[Two].Outcome == 4;
        Match.Fighters[One].bAuto = bAuto;
        Match.Fighters[One].Gear = TFDuelsGuns::PickFor(Match.Fighters[One].Settings);
        Match.Fighters[One].Pick = "";
        Join(One, Arena);
        if (Two >= 0)
        {
            Match.Fighters[Two].bAuto = false;
            Match.Fighters[Two].Gear = Match.Fighters[One].Gear;
            Join(Two, Arena);
        }
        if (B != nullptr)
        {
            Match.Setups++;
            Pair.bSetup = true;
            Pair.Setup = Match.Setups;
            Pair.SetupUntil = Gameplay::GetTimeSeconds() + SetupSeconds;
            FaceEachOther(One, Two);
        }
        Match.Sets.Add(Pair);
        Log(Pair.bBot ? "[TFDuels] A bot fight started." : "[TFDuels] A challenge started.");
        return true;
    }

    void Release(const AController Controller, bool bRest)
    {
        int32 Index = Controller == nullptr ? -1 : TFDuelsCore::IndexOf(Controller);
        if (Index < 0)
            return;
        UTFDuelsCoreState Match = TFDuelsCore::State();
        FTFDuelsFighter& Player = Match.Fighters[Index];
        if (Player.Outcome != 5)
            return;
        Player.bAuto = false;
        Player.Outcome = bRest ? 4 : 3;
        Player.Arena = bRest ? TFDuelsCore::RestArena : FMath::Min(Match.Duels, TFDuelsCore::ArenaCount - 1);
        Player.bNeedsSpawn = true;
        Player.Pick = "";
        Player.Mods = 0;
    }

    // Both go back to where they came from. UpdateBots takes the bot away.
    void End(int32 Index)
    {
        FTFDuelsSet Pair = TFDuelsCore::State().Sets[Index];
        TFDuelsCore::State().Sets.RemoveAt(Index);
        Release(Pair.A.Get(), Pair.bRestA);
        if (!Pair.bBot)
            Release(Pair.B.Get(), Pair.bRestB);
    }

    // ---- Bot fights ----

    // The key while resting, and the button in the menu. From a duel this gives the duel up.
    void ToggleBot(AController Controller)
    {
        UTFDuelsCoreState Match = TFDuelsCore::State();
        int32 Fighter = Controller == nullptr ? -1 : TFDuelsCore::IndexOf(Controller);
        if (Fighter < 0 || !Match.bRunning || !TFDuelsCore::IsReady(Controller))
            return;
        int32 Pair = SetOf(Controller);
        if (Pair >= 0 && !Match.Sets[Pair].bBot)
            return;
        if (Pair >= 0 && Match.Sets[Pair].bAuto)
        {
            // Alone in the ladder and already facing the bot: stay with it from now on.
            Match.Sets[Pair].bAuto = false;
            Match.Sets[Pair].bRestA = true;
            Match.Fighters[Fighter].bAuto = false;
            TFDuelsCore::Say(Controller, "BOT FIGHT", 2.0);
            return;
        }
        if (Pair >= 0)
        {
            End(Pair);
            return;
        }
        if (CountBots() >= MaxBots)
        {
            TFDuelsCore::Say(Controller, "ALL BOTS ARE BUSY", 3.0);
            return;
        }
        if (Match.Fighters[Fighter].Outcome != 4)
            TFDuelsCore::ToggleRest(Controller);
        // The list may have been reordered.
        if (Begin(Controller, nullptr, false))
            TFDuelsCore::Say(Controller, "BOT FIGHT", 2.0);
    }

    // Somebody alone in the ladder gets the bot until a second player is there.
    void UpdateAlone()
    {
        UTFDuelsCoreState Match = TFDuelsCore::State();
        if (TFDuelsCore::CountReady() > 1)
        {
            for (int32 Index = Match.Sets.Num() - 1; Index >= 0; Index--)
            {
                if (Match.Sets[Index].bAuto)
                    End(Index);
            }
            return;
        }
        for (int32 Index = 0; Index < Match.Fighters.Num(); Index++)
        {
            if (TFDuelsCore::CanFight(Match.Fighters[Index]) && Match.Fighters[Index].Outcome == 3 && Match.bRunning && CountBots() < MaxBots)
            {
                Begin(Match.Fighters[Index].Controller.Get(), nullptr, true);
                return;
            }
        }
    }

    // Gives every bot fight a bot and removes bots nobody fights.
    void UpdateBots(ADiscoveryGameState GameState)
    {
        UTFDuelsCoreState Match = TFDuelsCore::State();
        UAIBotSpawnerComponent Spawner = AIBotSpawnUtils::Get_Server();
        if (Spawner == nullptr)
            return;
        TArray<AAIBotController> Bots;
        GetAllActorsOfClass(Bots);
        for (AAIBotController Bot : Bots)
        {
            // A removed bot's controller lingers for a while.
            if (Bot.StateModel == nullptr || Bot.StateModel.bDestroyRequestExecuted || !TFDuelsCore::IsTestBot(Bot) || SetOf(Bot) >= 0)
                continue;
            bool bTaken = false;
            for (FTFDuelsSet& Pair : Match.Sets)
            {
                if (bTaken || !Pair.bBot || Pair.B.Get() != nullptr)
                    continue;
                Pair.B = Bot;
                bTaken = true;
            }
            if (!bTaken)
            {
                AIBotUtils::DestroyBotController_Server(Bot);
                Log("[TFDuels] Removed a bot.");
            }
        }
        float64 Now = Gameplay::GetTimeSeconds();
        if (Spawner.SpawnRequests.Num() > 0 || (Now < Match.NextBot && Match.NextBot - Now < 2.0))
            return;
        for (FTFDuelsSet& Pair : Match.Sets)
        {
            if (!Pair.bBot || Pair.B.Get() != nullptr)
                continue;
            Match.NextBot = Now + 1.0;
            TArray<AEmbarkSquad> Squads = SquadUtilities::CreateNewDiscoverySquads(1);
            if (Squads.Num() == 0)
                return;
            // Joining players are never put in a generated squad, so nobody ends up on the bot's team.
            Squads[0].bIsGeneratedSquad = true;
            GameState.AddSquads(Squads);

            FSpawnBotRequestEntry Entry;
            Entry.Squad = Squads[0];
            Entry.SquadSpawnStrategy = EBotSpawningSquadStrategy::Specified;
            Entry.OverallSpawnStrategy = EBotSpawningOverallStrategy::Explicit;
            Entry.SpawnLocation = TFDuelsCore::ArenaCenter(Pair.Arena) + TFDuelsCore::BotSpot;
            Entry.SpawnRotation = TFDuelsCore::BotFacing;
            // The duel system respawns it.
            Entry.OverridenRespawnStrategy = EBotRespawnStrategy::NoRespawn;
            Entry.bRespawnOnDeath = false;
            Entry.DesiredName = TFDuelsCore::BotName;
            Entry.bRequiresNavigationSublevel = false;
            Entry.bRunBehavior = false;
            Entry.MovementType = EAIMovementBotType::None;
            AIBotSpawnUtils::ConstructSpawnRequest_Server(Entry);
            Log("[TFDuels] Added a bot.");
            return;
        }
    }

    // The settings of the player this bot is fighting.
    FTFDuelsSettings SettingsFor(const AController Bot)
    {
        int32 Index = SetOf(Bot);
        int32 Player = Index < 0 ? -1 : TFDuelsCore::IndexOf(TFDuelsCore::State().Sets[Index].A.Get());
        return Player < 0 ? FTFDuelsSettings() : TFDuelsCore::State().Fighters[Player].Settings;
    }

    float64 HealthFactor(const AController Bot)
    {
        int32 Health = SettingsFor(Bot).Health;
        return Health == 0 ? 0.5 : (Health == 1 ? 1.0 : (Health == 2 ? 2.0 : 4.0));
    }

    // Half the distance between the two at the start of a round.
    float64 StartDistance(const AController Controller)
    {
        float64 Special = TFDuelsMods::StartDistance(TFDuelsMods::ModsOf(Controller));
        if (Special > 0.0)
            return Special;
        int32 Index = SetOf(Controller);
        if (Index < 0 || !TFDuelsCore::State().Sets[Index].bBot)
            return 1600.0;
        int32 Player = TFDuelsCore::IndexOf(TFDuelsCore::State().Sets[Index].A.Get());
        int32 Distance = Player < 0 ? 0 : TFDuelsCore::State().Fighters[Player].Settings.Distance;
        return Distance == 1 ? 400.0 : (Distance == 2 ? 900.0 : 1600.0);
    }

    // ---- Challenges ----

    int32 WinsOf(const FTFDuelsSettings&in Settings)
    {
        return Settings.Wins == 0 ? 3 : (Settings.Wins == 1 ? 5 : (Settings.Wins == 2 ? 7 : 10));
    }

    void Ready(const AController Controller)
    {
        int32 Index = SetOf(Controller);
        if (Index < 0 || !TFDuelsCore::State().Sets[Index].bSetup)
            return;
        FTFDuelsSet& Pair = TFDuelsCore::State().Sets[Index];
        if (Pair.A.Get() == Controller)
            Pair.bReadyA = !Pair.bReadyA;
        else
            Pair.bReadyB = !Pair.bReadyB;
    }

    // See ATFDuelsLink.Setup.
    FString SetupFor(const AController Controller)
    {
        int32 Index = SetOf(Controller);
        if (Index < 0 || !TFDuelsCore::State().Sets[Index].bSetup)
            return "";
        FTFDuelsSet& Pair = TFDuelsCore::State().Sets[Index];
        bool bA = Pair.A.Get() == Controller;
        int32 One = TFDuelsCore::IndexOf(Pair.A.Get());
        int32 Other = TFDuelsCore::IndexOf(bA ? Pair.B.Get() : Pair.A.Get());
        if (One < 0 || Other < 0)
            return "";
        FString Text;
        Text.Append(Pair.Setup);
        TFDuelsBoard::AddCell(Text, FMath::RoundToInt(SetupSeconds * 10.0));
        Text += "\t" + TFDuelsBoard::CleanName(TFDuelsCore::PlayerOf(bA ? Pair.B.Get() : Pair.A.Get()));
        TFDuelsBoard::AddCell(Text, TFDuelsCore::State().Fighters[Other].Settings.Mods);
        TFDuelsBoard::AddCell(Text, (bA ? Pair.bReadyB : Pair.bReadyA) ? 1 : 0);
        TFDuelsBoard::AddCell(Text, (bA ? Pair.bReadyA : Pair.bReadyB) ? 1 : 0);
        TFDuelsBoard::AddCell(Text, WinsOf(TFDuelsCore::State().Fighters[One].Settings));
        TFDuelsBoard::AddCell(Text, bA ? 1 : 0);
        return Text;
    }

    // Right after a challenge: both have to press the key.
    void OfferAgain(AController A, AController B)
    {
        for (int32 Side = 0; Side < 2; Side++)
        {
            AController Other = Side == 0 ? B : A;
            int32 Index = TFDuelsCore::IndexOf(Side == 0 ? A : B);
            if (Index < 0)
                continue;
            FTFDuelsFighter& Player = TFDuelsCore::State().Fighters[Index];
            Player.AgainWith = Other;
            Player.bAgain = false;
            Player.AgainUntil = Gameplay::GetTimeSeconds() + AgainSeconds;
            TFDuelsCore::SendCard(Index, "AGAIN", TFDuelsBoard::CleanName(TFDuelsCore::PlayerOf(Other)), AgainSeconds);
        }
    }

    // True if the key was about that.
    bool AcceptAgain(int32 Index)
    {
        UTFDuelsCoreState Match = TFDuelsCore::State();
        FTFDuelsFighter& Player = Match.Fighters[Index];
        AController Me = Player.Controller.Get();
        AController With = Player.AgainWith.Get();
        float64 Left = Player.AgainUntil - Gameplay::GetTimeSeconds();
        int32 Other = With == nullptr ? -1 : TFDuelsCore::IndexOf(With);
        if (Other < 0 || Left < -0.5 || Left > AgainSeconds || IsBusy(Me) || IsBusy(With) || Match.Fighters[Other].AgainWith.Get() != Me)
            return false;
        if (Player.bAgain)
            return true;
        Player.bAgain = true;
        if (Match.Fighters[Other].bAgain)
        {
            Player.AgainWith = nullptr;
            Match.Fighters[Other].AgainWith = nullptr;
            FTFDuelsPlan Plan;
            Plan.A = With;
            Plan.B = Me;
            Match.Plans.Add(Plan);
            TFDuelsCore::SendCard(Index, "NONE", "", 0.0);
            TFDuelsCore::SendCard(Other, "NONE", "", 0.0);
            return true;
        }
        TFDuelsCore::SendCard(Index, "ASKED", TFDuelsBoard::CleanName(TFDuelsCore::PlayerOf(With)), FMath::Max(0.5, Left));
        TFDuelsCore::SendCard(Other, "AGAINWANTED", TFDuelsBoard::CleanName(TFDuelsCore::PlayerOf(Me)), FMath::Max(0.5, Left));
        return true;
    }

    void Challenge(AController From, int32 PlayerId)
    {
        UTFDuelsCoreState Match = TFDuelsCore::State();
        int32 One = From == nullptr ? -1 : TFDuelsCore::IndexOf(From);
        if (One < 0)
            return;
        float64 Now = Gameplay::GetTimeSeconds();
        FTFDuelsFighter& Asker = Match.Fighters[One];
        if (Now < Asker.NextChallenge && Asker.NextChallenge - Now < 60.0)
        {
            TFDuelsCore::Say(From, "WAIT A MOMENT", 2.0);
            return;
        }
        for (int32 Two = 0; Two < Match.Fighters.Num(); Two++)
        {
            AController To = Match.Fighters[Two].Controller.Get();
            ADiscoveryPlayerState Player = TFDuelsCore::PlayerOf(To);
            if (Two == One || Player == nullptr || Player.IsABot() || Player.GetPlayerId() != PlayerId)
                continue;
            if (!TFDuelsCore::IsReady(To) || IsBusy(To) || IsBusy(From) || (Match.Fighters[Two].AskedBy.Get() != nullptr && Now < Match.Fighters[Two].AskedUntil))
            {
                TFDuelsCore::Say(From, "THEY ARE BUSY", 2.0);
                return;
            }
            Asker.NextChallenge = Now + ChallengeSeconds;
            Match.Fighters[Two].AskedBy = From;
            Match.Fighters[Two].AskedUntil = Now + ChallengeSeconds;
            FString Kind = "CHALLENGE";
            Kind.Append(WinsOf(Asker.Settings));
            TFDuelsCore::SendCard(Two, Kind, TFDuelsBoard::CleanName(TFDuelsCore::PlayerOf(From)), ChallengeSeconds);
            TFDuelsCore::Say(From, "CHALLENGE SENT", 2.0);
            return;
        }
        TFDuelsCore::Say(From, "THEY LEFT", 2.0);
    }

    // In a challenge, or about to be in one.
    bool IsBusy(const AController Controller)
    {
        int32 Index = SetOf(Controller);
        if (Index >= 0 && !TFDuelsCore::State().Sets[Index].bBot)
            return true;
        for (FTFDuelsPlan& Plan : TFDuelsCore::State().Plans)
        {
            if (Plan.A.Get() == Controller || Plan.B.Get() == Controller)
                return true;
        }
        return false;
    }

    // The accept key: a challenge first, otherwise a rematch.
    void Accept(AController Controller)
    {
        UTFDuelsCoreState Match = TFDuelsCore::State();
        int32 Index = Controller == nullptr ? -1 : TFDuelsCore::IndexOf(Controller);
        if (Index < 0)
            return;
        float64 Now = Gameplay::GetTimeSeconds();
        AController From = Match.Fighters[Index].AskedBy.Get();
        // A little longer than shown, for slow connections.
        if (From != nullptr && Now < Match.Fighters[Index].AskedUntil + 0.5)
        {
            Match.Fighters[Index].AskedBy = nullptr;
            int32 Other = TFDuelsCore::IndexOf(From);
            if (Other < 0 || IsBusy(From) || IsBusy(Controller))
            {
                TFDuelsCore::Say(Controller, "THEY ARE BUSY", 2.0);
                return;
            }
            FTFDuelsPlan Plan;
            Plan.A = From;
            Plan.B = Controller;
            Match.Plans.Add(Plan);
            TFDuelsCore::Say(From, "CHALLENGE ACCEPTED", 2.0);
            TFDuelsCore::Say(Controller, "CHALLENGE ACCEPTED", 2.0);
            return;
        }
        if (!AcceptAgain(Index))
            TFDuelsCore::AskRematch(Index);
    }

    // Starts agreed challenges as soon as neither player is in the middle of a ladder duel.
    void UpdatePlans()
    {
        UTFDuelsCoreState Match = TFDuelsCore::State();
        for (int32 Index = Match.Plans.Num() - 1; Index >= 0; Index--)
        {
            AController A = Match.Plans[Index].A.Get();
            AController B = Match.Plans[Index].B.Get();
            int32 One = A == nullptr ? -1 : TFDuelsCore::IndexOf(A);
            int32 Two = B == nullptr ? -1 : TFDuelsCore::IndexOf(B);
            if (One < 0 || Two < 0)
            {
                TFDuelsCore::Say(One < 0 ? B : A, "THEY LEFT", 2.0);
                Match.Plans.RemoveAt(Index);
                continue;
            }
            // If they are fighting each other, both just agreed to stop and nobody loses that duel.
            bool bBoth = Match.Fighters[One].Outcome == 0 && TFDuelsCore::OpponentOf(One) == Two;
            if (!bBoth && (Match.Fighters[One].Outcome == 0 || Match.Fighters[Two].Outcome == 0))
                continue;
            Match.Plans.RemoveAt(Index);
            if (SetOf(A) >= 0)
                End(SetOf(A));
            if (SetOf(B) >= 0)
                End(SetOf(B));
            if (!Begin(A, B, false))
            {
                TFDuelsCore::Say(A, "NO FREE ARENA", 2.0);
                TFDuelsCore::Say(B, "NO FREE ARENA", 2.0);
            }
        }
    }

    // ---- Rounds of a pair ----

    void StartRound(int32 Index)
    {
        UTFDuelsCoreState Match = TFDuelsCore::State();
        FTFDuelsSet& Pair = Match.Sets[Index];
        int32 One = TFDuelsCore::IndexOf(Pair.A.Get());
        int32 Two = TFDuelsCore::IndexOf(Pair.B.Get());
        Pair.Round++;
        Pair.bRunning = true;
        Pair.LiveAt = Gameplay::GetTimeSeconds() + TFDuelsCore::CountdownSeconds;
        if (Pair.bBot)
        {
            // Nobody else to share with, so always exactly what the player chose.
            Match.Fighters[One].Gear = TFDuelsGuns::PickFor(Match.Fighters[One].Settings);
            Match.Fighters[One].Pick = TFDuelsGuns::HasPreference(Match.Fighters[One].Settings) ? "YOUR PICK" : "RANDOM";
            Match.Fighters[Two].Gear = Match.Fighters[One].Gear;
            int32 Size = Match.Fighters[One].Settings.Size;
            EArchetypeSize Wanted = Size == 1 ? EArchetypeSize::Light : (Size == 2 ? EArchetypeSize::Medium : EArchetypeSize::Heavy);
            if (Size > 0 && Wanted != Match.Fighters[One].Gear.Size)
                Match.Fighters[Two].Gear = TFDuelsGuns::Pick(TFDuelsGuns::MaskOf(Size == 1 ? "L" : (Size == 2 ? "M" : "H"), 1) & NoLauncher, 0);
            // Its grenades are not bullets, so the accuracy setting would mean nothing.
            else if (TFDuelsGuns::IndexOf(Match.Fighters[Two].Gear.Gun.Get()) == 9)
                Match.Fighters[Two].Gear = TFDuelsGuns::Pick(TFDuelsGuns::MaskOf("M", 1) & NoLauncher, 0);
        }
        else
            TFDuelsGuns::PickShared(One, Two);
        for (int32 Side = 0; Side < 2; Side++)
        {
            FTFDuelsFighter& Player = Match.Fighters[Side == 0 ? One : Two];
            Player.Outcome = 5;
            Player.Arena = Pair.Arena;
            Player.Side = (Side + Pair.Round) % 2;
            Player.bNeedsSpawn = true;
            Player.bAppeared = false;
            Player.Now = FTFDuelsStats();
        }
        // Against the bot always what the player picked.
        int32 Theirs = Pair.bBot ? Match.Fighters[One].Settings.Mods : Match.Fighters[Two].Settings.Mods;
        TFDuelsMods::Begin(One, Two, Match.Fighters[One].Settings.Mods, Theirs, Pair.bBot);
        Pair.Strafe = FTFDuelsStrafe();
        if (!Pair.bBot && Pair.Round == 1)
        {
            FString Goal = "FIRST TO ";
            Goal.Append(Pair.WinsNeeded);
            TFDuelsCore::Say(Pair.A.Get(), Goal, 3.0);
            TFDuelsCore::Say(Pair.B.Get(), Goal, 3.0);
        }
    }

    // Loser is a player of a running pair.
    void Decide(int32 Winner, int32 Loser)
    {
        UTFDuelsCoreState Match = TFDuelsCore::State();
        int32 Index = SetOf(Match.Fighters[Loser].Controller.Get());
        if (Index < 0 || Winner < 0 || !Match.Sets[Index].bRunning)
            return;
        TFDuelsCore::CountResult(Winner, Loser);
        TFDuelsCore::SendSummaries(Winner, Loser);
        FTFDuelsSet& Pair = Match.Sets[Index];
        Pair.bRunning = false;
        bool bA = Match.Fighters[Winner].Controller.Get() == Pair.A.Get();
        if (bA)
            Pair.WinsA++;
        else
            Pair.WinsB++;
        AController Best = Match.Fighters[Winner].Controller.Get();
        AController Other = Match.Fighters[Loser].Controller.Get();
        if (Pair.bBot || FMath::Max(Pair.WinsA, Pair.WinsB) < Pair.WinsNeeded)
        {
            TFDuelsCore::Say(Best, "YOU WON", 2.0);
            TFDuelsCore::Say(Other, "YOU LOST", 2.0);
            return;
        }
        FString Score;
        Score.Append(bA ? Pair.WinsA : Pair.WinsB);
        Score += "-";
        Score.Append(bA ? Pair.WinsB : Pair.WinsA);
        TFDuelsCore::Say(Best, "CHALLENGE WON " + Score, 5.0);
        TFDuelsCore::Say(Other, "CHALLENGE LOST", 5.0);
        End(Index);
        OfferAgain(Best, Other);
    }

    void Update()
    {
        UTFDuelsCoreState Match = TFDuelsCore::State();
        for (int32 Index = Match.Sets.Num() - 1; Index >= 0; Index--)
        {
            AController A = Match.Sets[Index].A.Get();
            AController B = Match.Sets[Index].B.Get();
            int32 One = A == nullptr ? -1 : TFDuelsCore::IndexOf(A);
            int32 Two = B == nullptr ? -1 : TFDuelsCore::IndexOf(B);
            if (Match.Sets[Index].bBot)
            {
                if (One < 0)
                    End(Index);
                else if (Two < 0)
                    Match.Sets[Index].bRunning = false;
                if (One < 0 || Two < 0)
                    continue;
            }
            else if (One < 0 || Two < 0)
            {
                TFDuelsCore::Say(One < 0 ? B : A, "THEY LEFT", 3.0);
                End(Index);
                continue;
            }
            if (Match.Sets[Index].bSetup)
            {
                bool bReady = Match.Sets[Index].bReadyA && Match.Sets[Index].bReadyB;
                if (!bReady && Gameplay::GetTimeSeconds() < Match.Sets[Index].SetupUntil)
                    continue;
                Match.Sets[Index].bSetup = false;
                Match.Sets[Index].WinsNeeded = WinsOf(Match.Fighters[One].Settings);
            }
            if (!Match.Sets[Index].bRunning)
            {
                StartRound(Index);
                continue;
            }
            if (Gameplay::GetTimeSeconds() < Match.Sets[Index].LiveAt + TFDuelsCore::DuelSeconds || Match.Sets[Index].bBot)
                continue;
            if (!Match.Fighters[One].bAppeared || !Match.Fighters[Two].bAppeared)
            {
                Match.Sets[Index].bRunning = false;
                continue;
            }
            bool bFirst = TFDuelsCore::HealthShare(A) >= TFDuelsCore::HealthShare(B);
            Decide(bFirst ? One : Two, bFirst ? Two : One);
        }
    }

    // Shown in the corner: the opponent and the score.
    FString ScoreFor(const AController Controller)
    {
        int32 Index = SetOf(Controller);
        if (Index < 0)
            return "";
        FTFDuelsSet& Pair = TFDuelsCore::State().Sets[Index];
        bool bA = Pair.A.Get() == Controller;
        FString Text = Pair.bAuto ? "ALONE" : (Pair.bBot ? "BOT" : TFDuelsBoard::CleanName(TFDuelsCore::PlayerOf(bA ? Pair.B.Get() : Pair.A.Get())));
        TFDuelsBoard::AddCell(Text, bA ? Pair.WinsA : Pair.WinsB);
        TFDuelsBoard::AddCell(Text, bA ? Pair.WinsB : Pair.WinsA);
        return Text;
    }
}
