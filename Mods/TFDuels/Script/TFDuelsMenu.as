// Everything on a player's own screen besides the Tab board: the keys in the top left corner, the
// menu (F4), the result of a duel at the bottom, with the rematch in it, and the card for challenges.
// Layouts: Assets/WBP_Keys, WBP_Menu, WBP_Summary and WBP_Card, made by make_board.py. What the
// buttons look like is in TFDuelsKit.as.

class UTFDuelsMenuSubsystem : UScriptWorldSubsystem
{
    private ATFDuelsLink Link;
    private ATFDuelsStandings Standings;
    private float NextLook = 0.0f;

    private UTFDuelsWidget Keys;
    private FString KeysShown = "none";
    private UTFDuelsWidget Card;
    private FString CardSeen;
    private float CardLeft = 0.0f;
    private float CardFull = 1.0f;
    private UTFDuelsWidget Summary;
    private FString SummarySeen;
    private float SummaryLeft = 0.0f;
    private float SummaryAge = 0.0f;
    // The rematch shows in the result, not on the card.
    private bool bRematch = false;
    // What the server was told this player plays with, and how long it has been something else.
    private int32 Device = 0;
    private float DeviceTime = 0.0f;
    // How long it shows, and how long it takes to come and go.
    private const float SummaryTime = 5.0f;
    private const float FadeTime = 0.18f;
    private FString RulesSeen;
    // How long the meaning of new modifiers still shows.
    private float RulesLeft = 0.0f;
    private int32 Mods = 0;
    private FString LinesSeen;
    private TArray<AStaticMeshActor> Lines;
    // The challenge that is being prepared, or 0, and the time left for it.
    private int32 Setup = 0;
    private FString SetupSeen;
    private float SetupLeft = 0.0f;
    private int32 SetupShown = -1;
    // What was already there when joining is old news.
    private bool bCaughtUp = false;

    private UTFDuelsWidget Menu;
    private bool bOpen = false;
    private bool bRedraw = false;
    private float MenuTime = 0.0f;
    // 0 = weapons, 1 = bot, 2 = players, 3 = stats, 4 = modifiers
    private int32 Page = 0;
    private TArray<FString> ButtonNames;
    private TArray<UButton> Buttons;
    private int32 Held = -1;
    private int32 Hovered = -1;
    private FString RowsShown;
    private FString RecordShown;
    private FString LeadersShown;
    private int32 ModeShown = -1;
    // Player ids behind the challenge buttons.
    private TArray<int32> Ids;

    private FTFDuelsSettings Settings;
    private bool bLoaded = false;
    private bool bSend = true;
    private bool bSave = false;
    private float SendIn = 0.0f;

    UFUNCTION(BlueprintOverride, NotBlueprintCallable)
    bool ShouldCreateSubsystem(UObject SubsystemOuter) const
    {
        UWorld World = Cast<UWorld>(SubsystemOuter);
        return World != nullptr && World.IsGameWorld() && World.GetNetMode() != ENetMode::NM_DedicatedServer;
    }

    private UTFDuelsWidget Make(const FString&in Name, APlayerController Local, int32 Layer)
    {
        UClass Found = FSoftClassPath("/TFDuels/" + Name + "." + Name + "_C").TryLoadClass();
        UTFDuelsWidget Made = Found == nullptr ? nullptr : Cast<UTFDuelsWidget>(WidgetBlueprint::CreateWidget(Found, Local));
        if (Made != nullptr)
        {
            Made.Dress(Name);
            Made.AddToViewport(Layer);
        }
        return Made;
    }

    private void LookUp(APlayerController Local, float DeltaTime)
    {
        NextLook -= DeltaTime;
        if (NextLook > 0.0f || (System::IsValid(Link) && System::IsValid(Standings)))
            return;
        NextLook = 0.5f;
        TArray<ATFDuelsLink> Links;
        GetAllActorsOfClass(Links);
        for (ATFDuelsLink Entry : Links)
        {
            if (Entry.GetOwner() == Local && Entry != Link)
            {
                Link = Entry;
                bSend = true;
                bCaughtUp = false;
                Device = 0;
            }
        }
        TArray<ATFDuelsStandings> Boards;
        GetAllActorsOfClass(Boards);
        if (Boards.Num() > 0)
            Standings = Boards[0];
    }

    // ---- Settings ----

    private void Changed()
    {
        bRedraw = true;
        bSend = true;
        bSave = true;
        // Several clicks in a row go up together.
        SendIn = 0.4f;
    }

    private void UpdateSettings(float DeltaTime)
    {
        if (!bLoaded)
        {
            bLoaded = true;
            FString Text;
            if (RD_ModStorage::ReadText("settings.txt", Text))
                TFDuelsGuns::Read(Text, Settings);
            TFDuelsVoices::Load();
        }
        SendIn -= DeltaTime;
        if (!bSend || SendIn > 0.0f)
            return;
        bSend = false;
        FString Now = TFDuelsGuns::Write(Settings);
        Link.ServerSettings(Now);
        if (bSave)
            RD_ModStorage::WriteText("settings.txt", Now);
        bSave = false;
    }

    // Controller or mouse and keyboard, whichever was used last. The game's aim assist asks the same way.
    private void UpdateDevice(APlayerController Local, float DeltaTime)
    {
        int32 Now = UIEmbarkInputSystemHelper::IsUsingGamepad(Local) ? 2 : 1;
        DeviceTime = Now == Device ? 0.0f : DeviceTime + DeltaTime;
        // A bump against the mouse does not count.
        if (DeviceTime < 1.0f)
            return;
        Device = Now;
        DeviceTime = 0.0f;
        Link.ServerDevice(Now);
    }

    // ---- Corner, summary, card ----

    private void UpdateKeys(APlayerController Local)
    {
        TArray<FString> Pick;
        Link.Pick.ParseIntoArray(Pick, "\t", true);
        TArray<FString> Score;
        Link.Score.ParseIntoArray(Score, "\t", true);
        FString Head = "ARENAS";
        FString Text;
        if (Link.Mode == 0)
            Text = "F2|Rest\n";
        else if (Link.Mode == 1)
        {
            Head = "RESTING";
            Text = "F2|Rejoin\nF3|Spectate\nF5|Fight the bot\n";
        }
        else if (Link.Mode == 2)
        {
            Head = "WATCHING " + Link.Watching;
            Text = "LMB|Next player\nF3|Stop watching\nF2|Rejoin\nF5|Fight the bot\n";
        }
        else if (Link.Mode == 3)
        {
            Head = "BOT FIGHT";
            Text = "F5|Stop\nF2|Rejoin\n";
        }
        else if (Link.Mode == 4)
        {
            Head = "CHALLENGE";
            Text = Setup > 0 ? "F2|Leave\n" : "F2|Give up\n";
        }
        else
        {
            Head = "ALONE: BOT FIGHT";
            Text = "F2|Rest\n";
        }
        Text += "F4|Menu\nTAB|Scoreboard";
        FString Points = Score.Num() == 3 && Link.Mode != 5 ? Score[1] + " - " + Score[2] : FString("");
        FString Gun = Pick.Num() == 2 ? Pick[0] : FString("");
        FString Choice = Pick.Num() == 2 ? Pick[1].ToLower() : FString("");
        TArray<FString> Rival;
        Link.Versus.ParseIntoArray(Rival, "\t", true);
        FString Versus = Rival.Num() == 2 ? Rival[0] : FString("");
        if (Versus.Len() > 18)
            Versus = Versus.Left(16) + "...";
        if (!Versus.IsEmpty() && Link.Mode != 2)
            Versus = "vs " + Versus;
        FString With = Rival.Num() == 2 ? TFDuelsCore::DeviceName(String::Conv_StringToInt(Rival[1])) : FString("");
        // Never more than one at a time.
        int32 Rule = -1;
        for (int32 Mod = 0; Mod < TFDuelsMods::Count && Rule < 0; Mod++)
        {
            if (TFDuelsMods::Has(Mods, Mod))
                Rule = Mod;
        }
        bool bNotes = RulesLeft > 0.0f;
        FString Shown = Head + "\n" + Points + "\n" + Text + "\n" + Gun + "\n" + Choice + "\n" + Versus + "\n" + With + (bNotes ? "\nnotes" : "\n");
        Shown.Append(Rule);
        if (Shown == KeysShown)
            return;
        if (!System::IsValid(Keys))
            Keys = Make("WBP_Keys", Local, 80);
        if (!System::IsValid(Keys))
            return;
        KeysShown = Shown;
        Keys.Put("KeysHead", Head);
        Keys.ShowPart("KeysScore", !Points.IsEmpty());
        Keys.Put("KeysScore", Points);
        TArray<FString> Lines;
        Text.ParseIntoArray(Lines, "\n", true);
        for (int32 Index = 0; Index < 6; Index++)
        {
            FString Row = Keys.Number(Index);
            Keys.ShowPart("KeyLine" + Row, Index < Lines.Num());
            FString Name;
            FString Meaning;
            if (Index >= Lines.Num() || !Lines[Index].Split("|", Name, Meaning))
                continue;
            Keys.Put("Key" + Row, Name);
            Keys.Put("Meaning" + Row, Meaning);
        }
        Keys.ShowPart("KeysRound", !Gun.IsEmpty() || !Versus.IsEmpty() || Rule >= 0);
        Keys.ShowPart("KeysVersusLine", !Versus.IsEmpty());
        Keys.Put("KeysVersus", Versus);
        Keys.Put("KeysDevice", With);
        Keys.ShowPart("KeysGunLine", !Gun.IsEmpty());
        Keys.Put("KeysGun", Gun);
        Keys.Put("KeysPick", Choice);
        Keys.ShowPart("KeysMods", Rule >= 0);
        if (Rule < 0)
            return;
        Keys.Put("RuleName", TFDuelsMods::NameOf(Rule));
        Keys.Put("RuleNote", TFDuelsMods::NoteOf(Rule));
        Keys.ShowPart("RuleNote", bNotes);
    }

    // The modifiers of this round, for the panel in the corner, and the lines on the floor. Their
    // meaning only shows for a moment, and only when they are not the same as last round.
    private void UpdateRules(APlayerController Local, float DeltaTime)
    {
        if (Link.Rules != RulesSeen)
        {
            RulesSeen = Link.Rules;
            TArray<FString> Cells;
            RulesSeen.ParseIntoArray(Cells, "\t", true);
            if (Cells.Num() == 4)
            {
                int32 New = String::Conv_StringToInt(Cells[1]);
                if (New != Mods)
                    RulesLeft = New == 0 ? 0.0f : 5.0f;
                Mods = New;
                FString Wanted = Mods == 0 ? FString("") : Cells[1] + " " + Cells[2];
                if (Wanted != LinesSeen)
                {
                    LinesSeen = Wanted;
                    TFDuelsLines::Show(Lines, Mods, String::Conv_StringToInt(Cells[2]));
                }
            }
        }
        RulesLeft = FMath::Max(RulesLeft - DeltaTime, 0.0f);
    }

    // Opens the menu when a challenge is accepted and closes it when the challenge starts.
    private void UpdateSetup(APlayerController Local, float DeltaTime)
    {
        SetupLeft -= DeltaTime;
        if (Link.Setup != SetupSeen)
        {
            SetupSeen = Link.Setup;
            TArray<FString> Cells;
            SetupSeen.ParseIntoArray(Cells, "\t", true);
            int32 Old = Setup;
            Setup = Cells.Num() == 8 ? String::Conv_StringToInt(Cells[0]) : 0;
            bRedraw = true;
            if (Setup > 0 && Setup != Old)
            {
                SetupLeft = float32(String::Conv_StringToInt(Cells[1])) * 0.1f;
                Page = 4;
                if (!bOpen)
                    Open(Local);
            }
            else if (Setup == 0 && Old > 0 && bOpen)
                Close(Local);
        }
        if (Setup > 0 && FMath::CeilToInt(SetupLeft) != SetupShown)
        {
            SetupShown = FMath::CeilToInt(SetupLeft);
            bRedraw = true;
        }
    }

    // For at least this long.
    private void ShowSummary(float Time)
    {
        if (SummaryLeft <= 0.0f)
        {
            SummaryAge = 0.0f;
            Summary.ShowPart("SummarySize", true);
        }
        SummaryLeft = FMath::Max(SummaryLeft, Time);
    }

    private void UpdateSummary(APlayerController Local, float DeltaTime)
    {
        if (Link.Summary != SummarySeen)
        {
            SummarySeen = Link.Summary;
            TArray<FString> Cells;
            SummarySeen.ParseIntoArray(Cells, "\t", true);
            if (bCaughtUp && Cells.Num() == 11)
            {
                if (!System::IsValid(Summary))
                {
                    Summary = Make("WBP_Summary", Local, 81);
                    if (System::IsValid(Summary))
                        Summary.ShowPart("RematchBox", false);
                }
                if (System::IsValid(Summary))
                {
                    bool bWon = Cells[1] == "1";
                    Summary.Put("SummaryTitle", bWon ? "WON" : "LOST", bWon ? "Y100" : "W100");
                    Summary.Put("SummaryName", "vs " + Cells[2]);
                    Summary.Put("SummaryDevice", TFDuelsCore::DeviceName(String::Conv_StringToInt(Cells[10])));
                    Summary.Put("SummaryGun", Cells[9]);
                    Summary.Put("TheirsName", Cells[2]);
                    for (int32 Side = 0; Side < 2; Side++)
                    {
                        FString Row = Side == 0 ? "Mine" : "Theirs";
                        int32 First = 3 + Side * 3;
                        Summary.Put(Row + "Value1", Cells[First]);
                        Summary.Put(Row + "Value2", Summary.Number(String::Conv_StringToInt(Cells[First + 1]), "%"));
                        Summary.Put(Row + "Value3", Cells[First + 2]);
                    }
                    ShowSummary(SummaryTime);
                }
            }
        }
        if (SummaryLeft <= 0.0f || !System::IsValid(Summary))
            return;
        SummaryLeft -= DeltaTime;
        SummaryAge += DeltaTime;
        Summary.Fade(float64(FMath::Min(SummaryAge, SummaryLeft) / FadeTime));
        if (SummaryLeft <= 0.0f)
            Summary.ShowPart("SummarySize", false);
    }

    // Rematches show inside the result, challenges on a card of their own.
    private void UpdateCard(APlayerController Local, float DeltaTime)
    {
        if (Link.Card != CardSeen)
        {
            CardSeen = Link.Card;
            TArray<FString> Cells;
            CardSeen.ParseIntoArray(Cells, "\t", true);
            CardLeft = 0.0f;
            bRematch = false;
            if (bCaughtUp && Cells.Num() == 4 && Cells[1] != "NONE")
            {
                CardFull = FMath::Max(0.1f, float32(String::Conv_StringToInt(Cells[3])) * 0.1f);
                CardLeft = CardFull;
                FString Title = "REMATCH NEXT ROUND?";
                if (Cells[1].StartsWith("CHALLENGE"))
                    Title = "CHALLENGES YOU, FIRST TO " + Cells[1].RightChop(9);
                else if (Cells[1] == "WANTED")
                    Title = "WANTS A REMATCH";
                else if (Cells[1] == "ASKED")
                    Title = "REMATCH ASKED";
                else if (Cells[1] == "AGAIN")
                    Title = "PLAY IT AGAIN?";
                else if (Cells[1] == "AGAINWANTED")
                    Title = "WANTS TO PLAY IT AGAIN";
                bRematch = !Cells[1].StartsWith("CHALLENGE") && System::IsValid(Summary);
                bool bAsked = Cells[1] == "ASKED";
                if (bRematch)
                {
                    bool bWanted = Cells[1] == "WANTED" || Cells[1] == "AGAINWANTED";
                    Summary.ShowPart("RematchKeyBox", !bAsked);
                    Summary.Put("RematchTitle", bWanted ? "THEY WANT " + FString(Cells[1] == "WANTED" ? "A REMATCH" : "TO PLAY IT AGAIN") : Title, bWanted ? "Y100" : "W100");
                    Summary.Put("RematchNote", bAsked ? "Waiting for " + Cells[2] : (bWanted ? FString("Press to accept") : "Press to ask " + Cells[2]));
                    ShowSummary(CardLeft);
                }
                else
                {
                    if (!System::IsValid(Card))
                        Card = Make("WBP_Card", Local, 82);
                    if (System::IsValid(Card))
                    {
                        Card.ShowPart("CardKeyBox", !bAsked);
                        Card.Put("CardName", Cells[2]);
                        Card.Put("CardTitle", Title);
                    }
                }
            }
            ShowCards();
        }
        if (CardLeft <= 0.0f)
            return;
        CardLeft -= DeltaTime;
        UTFDuelsWidget Place = bRematch ? Summary : Card;
        if (System::IsValid(Place))
        {
            UWidget Bar = Place.FindWidget(FName(bRematch ? "RematchBar" : "CardBar"));
            if (Bar != nullptr)
                Bar.SetRenderScale(FVector2D(FMath::Clamp(float64(CardLeft / CardFull), 0.0, 1.0), 1.0));
        }
        if (!bRematch && System::IsValid(Card))
        {
            Card.Fade(float64(FMath::Min(CardFull - CardLeft, CardLeft) / FadeTime));
            // Above the result while that is there.
            UWidget Below = SummaryLeft > 0.0f && System::IsValid(Summary) ? Summary.FindWidget(n"SummarySize") : nullptr;
            Card.SetRenderTranslation(FVector2D(0.0, Below == nullptr ? 0.0 : -Below.GetDesiredSize().Y - 12.0));
        }
        if (CardLeft <= 0.0f)
            ShowCards();
    }

    private void ShowCards()
    {
        if (System::IsValid(Card))
            Card.ShowPart("CardSize", CardLeft > 0.0f && !bRematch);
        if (System::IsValid(Summary))
            Summary.ShowPart("RematchBox", CardLeft > 0.0f && bRematch);
    }

    // ---- Menu ----

    private void AddButton(const FString&in Name)
    {
        UButton Found = Cast<UButton>(Menu.FindWidget(FName(Name + "Click")));
        if (Found == nullptr)
        {
            Error("[TFDuels] The menu has no button " + Name);
            return;
        }
        ButtonNames.Add(Name);
        Buttons.Add(Found);
    }

    // The lines with choices next to each other: 0-5 the bot, 6 and 7 the length of challenges (on
    // two pages), 8 the Light ability.
    private int32 ChoicesOf(int32 Option) const
    {
        return Option == 0 ? 10 : (Option == 2 || Option == 8 ? 2 : 4);
    }

    private bool IsChosen(int32 Option, int32 Index) const
    {
        if (Option == 0)
            return Settings.Accuracy == Index * 10;
        if (Option == 1)
            return Settings.Moves == Index;
        if (Option == 2)
            return Settings.Jumps == Index;
        if (Option == 3)
            return Settings.Distance == Index;
        if (Option == 4)
            return Settings.Health == Index;
        if (Option == 5)
            return Settings.Size == Index;
        if (Option == 8)
            return (Settings.Specs & (1 << Index)) != 0;
        return Settings.Wins == Index;
    }

    private void Choose(int32 Option, int32 Index)
    {
        if (Option == 0)
            Settings.Accuracy = Index * 10;
        else if (Option == 1)
            Settings.Moves = Index;
        else if (Option == 2)
            Settings.Jumps = Index;
        else if (Option == 3)
            Settings.Distance = Index;
        else if (Option == 4)
            Settings.Health = Index;
        else if (Option == 5)
            Settings.Size = Index;
        else if (Option == 8)
            Settings.Specs = Settings.Specs ^ (1 << Index);
        else
            Settings.Wins = Index;
    }

    // Whoever sent the challenge sets its length. 0 = that is you, or there is no challenge.
    private int32 TheirLength() const
    {
        TArray<FString> Cells;
        SetupSeen.ParseIntoArray(Cells, "\t", true);
        return Setup > 0 && Cells.Num() == 8 && Cells[7] != "1" ? String::Conv_StringToInt(Cells[6]) : 0;
    }

    private bool CanClick(const FString&in Name) const
    {
        if (Name == "Fight")
            return Link.Mode != 4;
        if (Name.StartsWith("Pick6") || Name.StartsWith("Pick7"))
            return TheirLength() == 0;
        return true;
    }

    private void Open(APlayerController Local)
    {
        if (!System::IsValid(Menu))
        {
            Menu = Make("WBP_Menu", Local, 110);
            if (!System::IsValid(Menu))
                return;
            ButtonNames.Empty();
            Buttons.Empty();
            for (int32 Index = 0; Index < 5; Index++)
                AddButton("Tab" + Menu.Number(Index));
            AddButton("Close");
            AddButton("Voices");
            for (int32 Index = 0; Index < 6; Index++)
                AddButton("Preset" + Menu.Number(Index));
            for (int32 Index = 0; Index < 3; Index++)
                AddButton("Class" + Menu.Number(Index));
            for (int32 Index = 0; Index < TFDuelsGuns::Count; Index++)
                AddButton("Gun" + Menu.Number(Index));
            for (int32 Option = 0; Option < 9; Option++)
            {
                for (int32 Index = 0; Index < ChoicesOf(Option); Index++)
                    AddButton("Pick" + Menu.Number(Option) + "_" + Menu.Number(Index));
            }
            AddButton("Fight");
            for (int32 Index = 0; Index < 11; Index++)
                AddButton("Ask" + Menu.Number(Index));
            for (int32 Index = 0; Index < TFDuelsMods::Count; Index++)
                AddButton("Mod" + Menu.Number(Index));
            AddButton("Surprise");
            AddButton("Clear");
            AddButton("Ready");
        }
        bOpen = true;
        bRedraw = true;
        Held = -1;
        Hovered = -1;
        MenuTime = 0.0f;
        Menu.Fade(0.0);
        Menu.ShowArea("MenuRoot", true);
        TakeInput(Local);
    }

    private void Close(APlayerController Local)
    {
        bOpen = false;
        if (System::IsValid(Menu))
            Menu.ShowArea("MenuRoot", false);
        // Whatever is still to be sent goes now.
        SendIn = 0.0f;
        ADiscoveryPlayerController Player = Cast<ADiscoveryPlayerController>(Local);
        if (Player != nullptr && Player.LookMoveInputComponent != nullptr)
            Player.LookMoveInputComponent.UnlockLooking(this);
        // The game's own menu or chat may have taken over meanwhile.
        ADiscoveryHUD Hud = Cast<ADiscoveryHUD>(Local.GetHUD());
        if (Hud != nullptr && Hud.ScreenRouter != nullptr && Hud.ScreenRouter.GetCurrentMenuPath().IsValid())
            return;
        EmbarkWidget::SetInputMode_GameOnly_WithoutForceFocus(Local, true);
        Local.SetbShowMouseCursor(false);
    }

    private void TakeInput(APlayerController Local)
    {
        Widget::SetInputMode_GameAndUIEx(Local, Cast<UWidget>(nullptr), EMouseLockMode::DoNotLock, false, true);
        Local.SetbShowMouseCursor(true);
        ADiscoveryPlayerController Player = Cast<ADiscoveryPlayerController>(Local);
        if (Player != nullptr && Player.LookMoveInputComponent != nullptr)
            Player.LookMoveInputComponent.LockLooking(this);
    }

    private void UpdateMenu(APlayerController Local, float DeltaTime)
    {
        if (!bOpen || !System::IsValid(Menu))
            return;
        if (MenuTime < FadeTime)
        {
            MenuTime += DeltaTime;
            Menu.Fade(float64(MenuTime / FadeTime));
        }
        // The game hides the cursor again when a new round gives the player a new body.
        if (!Local.GetbShowMouseCursor())
            TakeInput(Local);
        int32 Pressed = -1;
        int32 Over = -1;
        for (int32 Index = 0; Index < Buttons.Num(); Index++)
        {
            if (!CanClick(ButtonNames[Index]))
                continue;
            if (Buttons[Index].IsPressed())
                Pressed = Index;
            if (Buttons[Index].IsHovered())
                Over = Index;
        }
        if (Over != Hovered)
        {
            Hovered = Over;
            if (Over >= 0)
                TFDuelsKit::Hovered();
            bRedraw = true;
        }
        if (Pressed >= 0 && Pressed != Held)
        {
            TFDuelsKit::Pressed(ButtonNames[Pressed] == "Close");
            Click(Local, ButtonNames[Pressed]);
        }
        Held = Pressed;
        if (!bOpen)
            return;
        FString Rows = System::IsValid(Standings) ? Standings.Rows : FString("");
        FString Leaders = System::IsValid(Standings) ? Standings.Leaders : FString("");
        if ((Page == 2 && Rows != RowsShown) || (Page == 3 && (Link.Record != RecordShown || Leaders != LeadersShown)) || Link.Mode != ModeShown)
            bRedraw = true;
        if (!bRedraw)
            return;
        bRedraw = false;
        RowsShown = Rows;
        LeadersShown = Leaders;
        RecordShown = Link.Record;
        ModeShown = Link.Mode;
        Draw(Local);
    }

    // The number at the end of a button's name, if it starts with this. Otherwise -1.
    private int32 After(const FString&in Name, const FString&in Start) const
    {
        return Name.StartsWith(Start) ? String::Conv_StringToInt(Name.RightChop(Start.Len())) : -1;
    }

    private void Click(APlayerController Local, const FString&in Name)
    {
        if (Name == "Close")
        {
            Close(Local);
            return;
        }
        if (Name == "Voices")
        {
            TFDuelsVoices::Switch(Local);
            bRedraw = true;
            return;
        }
        if (Name == "Fight")
        {
            // The settings have to be there first.
            Link.ServerSettings(TFDuelsGuns::Write(Settings));
            Link.ServerPress(2, 0);
            Close(Local);
            return;
        }
        if (Name == "Ready")
        {
            // What was just clicked has to be there first.
            Link.ServerSettings(TFDuelsGuns::Write(Settings));
            Link.ServerPress(5, 0);
            return;
        }
        if (After(Name, "Tab") >= 0)
        {
            Page = After(Name, "Tab");
            bRedraw = true;
            return;
        }
        if (After(Name, "Ask") >= 0)
        {
            int32 Row = After(Name, "Ask");
            if (Row < Ids.Num())
                Link.ServerPress(4, Ids[Row]);
            return;
        }
        if (Name == "Surprise")
            Settings.Mods = TFDuelsMods::Surprise();
        else if (Name == "Clear")
            Settings.Mods = 0;
        else if (After(Name, "Mod") >= 0)
            Settings.Mods = Settings.Mods ^ (1 << After(Name, "Mod"));
        else if (After(Name, "Preset") >= 0)
            Settings.Guns = TFDuelsGuns::Preset(After(Name, "Preset"));
        else if (After(Name, "Class") >= 0)
        {
            int32 Index = After(Name, "Class");
            int32 Guns = TFDuelsGuns::MaskOf(Index == 0 ? "L" : (Index == 1 ? "M" : "H"), 1);
            // All of them on, or if they already are, all off.
            Settings.Guns = (Settings.Guns & Guns) == Guns ? Settings.Guns & (TFDuelsGuns::All - Guns) : Settings.Guns | Guns;
        }
        else if (After(Name, "Gun") >= 0)
            Settings.Guns = Settings.Guns ^ (1 << After(Name, "Gun"));
        else if (Name.StartsWith("Pick"))
        {
            FString Option;
            FString Index;
            if (Name.RightChop(4).Split("_", Option, Index))
                Choose(String::Conv_StringToInt(Option), String::Conv_StringToInt(Index));
        }
        Changed();
    }

    private FString Choice(int32 Index, const FString&in Names) const
    {
        TArray<FString> Parts;
        Names.ParseIntoArray(Parts, "|", true);
        return Parts[Index];
    }

    private bool Over(const FString&in Name) const
    {
        return Hovered >= 0 && ButtonNames[Hovered] == Name;
    }

    private void ShowChoice(const FString&in Name, bool bOn)
    {
        Menu.ShowChoice(Name, bOn, Over(Name));
    }

    private void ShowOption(int32 Option)
    {
        for (int32 Index = 0; Index < ChoicesOf(Option); Index++)
            ShowChoice("Pick" + Menu.Number(Option) + "_" + Menu.Number(Index), IsChosen(Option, Index));
    }

    private void ShowLength(int32 Option)
    {
        int32 Theirs = TheirLength();
        Menu.Put("Hint" + Menu.Number(Option), Theirs > 0 ? "Whoever sent the challenge decides." : "Wins needed in challenges you send.");
        if (Theirs == 0)
        {
            ShowOption(Option);
            return;
        }
        for (int32 Index = 0; Index < 4; Index++)
            Menu.ShowFixed("Pick" + Menu.Number(Option) + "_" + Menu.Number(Index), String::Conv_StringToInt(Choice(Index, "3|5|7|10")) == Theirs);
    }

    private void Draw(APlayerController Local)
    {
        for (int32 Index = 0; Index < 5; Index++)
        {
            FString Tab = "Tab" + Menu.Number(Index);
            Menu.ShowTab(Tab, Page == Index, Over(Tab));
            Menu.ShowArea("Page" + Menu.Number(Index), Page == Index);
        }
        Menu.ShowPlain("Close", Over("Close"));
        bool bMuted = TFDuelsVoices::State().bMuted;
        Menu.Put("VoicesText", bMuted ? "COMMENTATORS: MUTED" : "COMMENTATORS: ON");
        ShowChoice("Voices", bMuted);
        if (Page == 0)
            DrawWeapons();
        else if (Page == 1)
            DrawBot();
        else if (Page == 2)
            DrawPlayers(Local);
        else if (Page == 3)
            DrawStats(Local);
        else
            DrawMods();
    }

    private void DrawMods()
    {
        TArray<FString> Cells;
        SetupSeen.ParseIntoArray(Cells, "\t", true);
        bool bSetup = Setup > 0 && Cells.Num() == 8;
        int32 Theirs = bSetup ? String::Conv_StringToInt(Cells[3]) : 0;
        bool bTheyReady = bSetup && Cells[4] == "1";
        bool bReady = bSetup && Cells[5] == "1";
        Menu.Put("ModsTitle", bSetup ? "CHALLENGE: VS " + Cells[2] : FString("ROUND MODIFIERS"));
        for (int32 Mod = 0; Mod < TFDuelsMods::Count; Mod++)
        {
            FString Name = "Mod" + Menu.Number(Mod);
            bool bOn = TFDuelsMods::Has(Settings.Mods, Mod);
            ShowChoice(Name, bOn);
            Menu.Put(Name + "Tag", !TFDuelsMods::Has(Theirs, Mod) ? "" : (bOn ? "BOTH" : "THEY WANT IT"));
        }
        Menu.ShowPart("ModsPairs", !bSetup);
        Menu.ShowPlain("Surprise", Over("Surprise"));
        Menu.ShowPlain("Clear", Over("Clear"));
        ShowLength(6);
        Menu.ShowArea("Ready", bSetup);
        Menu.ShowPart("ReadyNote", bSetup);
        if (!bSetup)
            return;
        if (bReady)
        {
            Menu.Put("ReadyText", "READY");
            ShowChoice("Ready", true);
        }
        else
            Menu.ShowMain("Ready", "PRESS WHEN READY", Over("Ready"));
        Menu.Put("ReadyNote", (bTheyReady ? Cells[2] + " is ready. " : Cells[2] + " is still choosing. ") + "Starts in " + Menu.Number(FMath::Max(0, SetupShown)) + " seconds at the latest.");
    }

    private void DrawWeapons()
    {
        int32 Guns = Settings.Guns;
        FString Note = "You and your opponent take turns choosing. If only one of you picks, some rounds are random. Changes count from the next round.";
        if (Guns == 0)
            Note = "Nothing is picked, so any gun can come up.";
        Menu.Put("WeaponsNote", Note);
        for (int32 Index = 0; Index < 6; Index++)
            ShowChoice("Preset" + Menu.Number(Index), Guns == TFDuelsGuns::Preset(Index));
        for (int32 Index = 0; Index < 3; Index++)
        {
            FString Id = Menu.Number(Index);
            int32 Mine = TFDuelsGuns::MaskOf(Index == 0 ? "L" : (Index == 1 ? "M" : "H"), 1);
            int32 Whole = 0;
            int32 Picked = 0;
            for (int32 Gun = 0; Gun < TFDuelsGuns::Count; Gun++)
            {
                if (!TFDuelsGuns::Has(Mine, Gun))
                    continue;
                Whole++;
                Picked += TFDuelsGuns::Has(Guns, Gun) ? 1 : 0;
            }
            Menu.Put("ClassCount" + Id, Menu.Number(Picked) + " of " + Menu.Number(Whole));
            ShowChoice("Class" + Id, Picked == Whole);
        }
        for (int32 Gun = 0; Gun < TFDuelsGuns::Count; Gun++)
        {
            FString Name = "Gun" + Menu.Number(Gun);
            Menu.Put(Name + "Text", TFDuelsCore::NameOf(TFDuelsGuns::CardOf(Gun)).ToUpper());
            ShowChoice(Name, TFDuelsGuns::Has(Guns, Gun));
        }
        ShowOption(8);
    }

    private void DrawBot()
    {
        for (int32 Option = 0; Option < 6; Option++)
            ShowOption(Option);
        if (Link.Mode == 4)
        {
            Menu.Put("FightText", "FIGHT THE BOT");
            Menu.ShowFixed("Fight", false);
        }
        else
            Menu.ShowMain("Fight", Link.Mode == 3 ? "STOP THE BOT FIGHT" : "FIGHT THE BOT", Over("Fight"));
        Menu.ShowPart("FightNote", Link.Mode == 0 || Link.Mode == 4);
        Menu.Put("FightNote", Link.Mode == 4 ? "Finish your challenge first." : "Starting now gives up the duel you are in.");
    }

    private void DrawPlayers(APlayerController Local)
    {
        ShowLength(7);
        Ids.Empty();
        TArray<FString> Names;
        TArray<FString> States;
        TArray<FString> Devices;
        TArray<FString> Lines;
        if (System::IsValid(Standings))
            Standings.Rows.ParseIntoArray(Lines, "\n", true);
        int32 MyId = Local.GetPlayerState() == nullptr ? -1 : Local.GetPlayerState().GetPlayerId();
        for (const FString& Row : Lines)
        {
            TArray<FString> Cells;
            Row.ParseIntoArray(Cells, "\t", true);
            if (Cells.Num() < 16 || Names.Num() >= 11 || Cells[3] == TFDuelsCore::BotName || String::Conv_StringToInt(Cells[1]) == MyId)
                continue;
            Ids.Add(String::Conv_StringToInt(Cells[1]));
            Names.Add(Cells[3]);
            Devices.Add(Cells.Num() < 17 ? FString("") : TFDuelsCore::DeviceName(String::Conv_StringToInt(Cells[16])));
            int32 Outcome = String::Conv_StringToInt(Cells[2]);
            States.Add(Outcome == 4 ? FString("Resting") : (Outcome == 3 ? FString("Waiting") : (Outcome == 5 ? FString("Bot or challenge") : "Arena " + Menu.Number(String::Conv_StringToInt(Cells[0]) + 1))));
        }
        for (int32 Row = 0; Row < 11; Row++)
        {
            FString Id = Menu.Number(Row);
            Menu.ShowArea("Person" + Id, Row < Names.Num());
            if (Row >= Names.Num())
                continue;
            Menu.Put("PersonName" + Id, Names[Row]);
            Menu.Put("PersonState" + Id, States[Row]);
            Menu.Put("PersonDevice" + Id, Devices[Row]);
            Menu.ShowPlain("Ask" + Id, Over("Ask" + Id));
        }
        Menu.ShowPart("NoPlayers", Names.Num() == 0);
    }

    private void DrawStats(APlayerController Local)
    {
        TArray<FString> Cells;
        Link.Record.ParseIntoArray(Cells, "\t", true);
        bool bAny = Cells.Num() >= 12;
        TArray<int32> Own;
        Own.SetNum(12);
        for (int32 Cell = 1; Cell < 12 && bAny; Cell++)
            Own[Cell] = String::Conv_StringToInt(Cells[Cell]);
        TArray<FString> Values;
        Values.Add(Menu.Number(Own[1]));
        Values.Add(Menu.Number(Own[2]));
        Values.Add(Menu.Number(TFDuelsBoard::Percent(Own[1], Own[1] + Own[2]), "%"));
        Values.Add(Menu.Number(TFDuelsBoard::Percent(Own[6], Own[5]), "%"));
        Values.Add(Menu.Number(TFDuelsBoard::Percent(Own[8], Own[7]), "%"));
        Values.Add(Menu.Number(Own[4]));
        for (int32 Tile = 0; Tile < 6; Tile++)
            Menu.Put("OwnValue" + Menu.Number(Tile), Values[Tile]);

        // Guns played most on top. Eight fit.
        TArray<int32> Order;
        TArray<int32> Played;
        for (int32 Gun = 0; Gun < TFDuelsGuns::Kinds && Cells.Num() >= 12 + (Gun + 1) * 4; Gun++)
        {
            int32 Duels = String::Conv_StringToInt(Cells[12 + Gun * 4]) + String::Conv_StringToInt(Cells[13 + Gun * 4]);
            if (Duels == 0)
                continue;
            int32 Place = 0;
            while (Place < Order.Num() && Played[Place] >= Duels)
                Place++;
            Order.Insert(Gun, Place);
            Played.Insert(Duels, Place);
        }
        ShowRow("GunHead", "Gun|Duels|Wins|Accuracy");
        Menu.ShowPart("GunHead", Order.Num() > 0);
        for (int32 Row = 0; Row < 8; Row++)
        {
            FString Id = "GunRow" + Menu.Number(Row);
            Menu.ShowPart(Id, Row < Order.Num());
            if (Row >= Order.Num())
                continue;
            int32 At = 12 + Order[Row] * 4;
            int32 Won = String::Conv_StringToInt(Cells[At]);
            ShowRow(Id, TFDuelsCore::NameOf(TFDuelsGuns::CardOf(Order[Row])) + "|" + Menu.Number(Played[Row]) + "|" + Menu.Number(TFDuelsBoard::Percent(Won, Played[Row]), "%")
                + "|" + Menu.Number(TFDuelsBoard::Percent(String::Conv_StringToInt(Cells[At + 3]), String::Conv_StringToInt(Cells[At + 2])), "%"));
        }

        ShowRow("LeadHead", "Player|Wins|Losses|Accuracy|Streak");
        TArray<FString> Lines;
        LeadersShown.ParseIntoArray(Lines, "\n", true);
        for (int32 Row = 0; Row < 10; Row++)
        {
            FString Id = "LeadRow" + Menu.Number(Row);
            Menu.ShowPart(Id, Row < Lines.Num());
            if (Row >= Lines.Num())
                continue;
            TArray<FString> Parts;
            Lines[Row].ParseIntoArray(Parts, "\t", true);
            if (Parts.Num() == 5)
                ShowRow(Id, Parts[0].Replace("|", " ") + "|" + Parts[1] + "|" + Parts[2] + "|" + Menu.Number(String::Conv_StringToInt(Parts[3]), "%") + "|" + Parts[4]);
        }
        Menu.ShowPart("LeadHead", Lines.Num() > 0);
        Menu.ShowPart("NoLeaders", Lines.Num() == 0);
    }

    private void ShowRow(const FString&in Name, const FString&in Values)
    {
        TArray<FString> Parts;
        Values.ParseIntoArray(Parts, "|", true);
        for (int32 Cell = 0; Cell < Parts.Num(); Cell++)
            Menu.Put(Name + "Cell" + Menu.Number(Cell), Parts[Cell]);
    }

    UFUNCTION(BlueprintOverride, NotBlueprintCallable)
    void Tick(float DeltaTime)
    {
        APlayerController Local = Gameplay::GetPlayerController(0);
        if (!System::IsValid(Local) || !TFDuelsCore::IsHere(Local.GetWorld()))
            return;
        LookUp(Local, DeltaTime);
        if (!System::IsValid(Link))
        {
            if (bOpen)
                Close(Local);
            return;
        }
        UpdateSettings(DeltaTime);
        UpdateDevice(Local, DeltaTime);
        if (Local.WasInputKeyJustPressed(EKeys::F4))
        {
            if (bOpen)
                Close(Local);
            else
                Open(Local);
        }
        else if (bOpen && Local.WasInputKeyJustPressed(EKeys::Escape))
            Close(Local);
        if (Local.WasInputKeyJustPressed(EKeys::F2))
            Link.ServerPress(0, 0);
        else if ((Link.Mode == 1 || Link.Mode == 2) && Local.WasInputKeyJustPressed(EKeys::F3))
            Link.ServerPress(1, 0);
        else if (Link.Mode >= 1 && Link.Mode <= 3 && Local.WasInputKeyJustPressed(EKeys::F5))
            Link.ServerPress(2, 0);
        if (Local.WasInputKeyJustPressed(EKeys::F6))
            Link.ServerPress(3, 0);
        UpdateSetup(Local, DeltaTime);
        UpdateRules(Local, DeltaTime);
        UpdateKeys(Local);
        UpdateSummary(Local, DeltaTime);
        UpdateCard(Local, DeltaTime);
        bCaughtUp = true;
        UpdateMenu(Local, DeltaTime);
    }
}
