// The guns of this mode, the presets in the menu, and how a round's gun is picked from what the
// players like. A preference is a set of guns in one number: bit 0 is the first gun, and so on.

// What a player chose in the menu. Their own game keeps it and sends it when they join.
struct FTFDuelsSettings
{
    // 0 = no preference
    int32 Guns = 0;
    // 1 = dash, 2 = grapple; 0 or 3 = no preference
    int32 Specs = 0;
    // The practice bot. Accuracy is in percent, 0 = it does not shoot.
    int32 Accuracy = 0;
    // 0 = stands still, 1 = slow, 2 = normal, 3 = fast
    int32 Moves = 2;
    // 0 = any, 1 = close, 2 = medium, 3 = far
    int32 Distance = 0;
    int32 Jumps = 1;
    // 0 = half, 1 = normal, 2 = double, 3 = four times
    int32 Health = 1;
    // 0 = the player's class, 1 = Light, 2 = Medium, 3 = Heavy
    int32 Size = 0;
    // Round modifiers, see TFDuelsMods.as.
    int32 Mods = 0;
    // Length of a challenge this player starts: 0 = first to 3, 1 = 5, 2 = 7, 3 = 10
    int32 Wins = 1;
}

namespace TFDuelsGuns
{
    // Only add at the end: players' saved choices count from the top.
    // Asset name, class, kind (A = automatic, S = semi-automatic, B = burst, O = one shot at a time).
    const FString List = "SilencedPistol L S,Pistol_Beretta93R L B,Sniper_01 L O,Mac11 L A,SMG_MP5_01 L A,BattleRifle_01 L S,AssaultRifleLight_01 L A,AssaultRifle_01 M A,Revolver M S,Launcher_01 M O,SMG_Medium_01 M A,BattleRifleLeverAction_01 M O,AssaultRifle_SCAR M A,BattleRifle_02 M S,AssaultRifle_Famas_01 M B,AssaultRifleHeavy_01 H A,RevolverHeavy_01 H O,LMG_LewisGun_01 H A,LMG H A,PistolDual_01 H S,LightningGun M A,LightningGun L A,LightningGun H A";
    const int32 Count = 23;
    const int32 All = 8388607;
    // Different guns. What follows them in the list are the same guns again, for another class.
    const int32 Kinds = 21;
    // Its first place in the list, which is the one IndexOf gives. A beam of 25 m, and a head counts like the rest of the body.
    const int32 Lightning = 20;
    // Every so often the gun is anything at all, whatever the players like.
    const float64 RandomShare = 0.2;

    TArray<FString> Parts(int32 Gun)
    {
        TArray<FString> Rows;
        List.ParseIntoArray(Rows, ",", true);
        TArray<FString> Cells;
        if (Gun >= 0 && Gun < Rows.Num())
            Rows[Gun].ParseIntoArray(Cells, " ", true);
        return Cells;
    }

    EArchetypeSize SizeOf(int32 Gun)
    {
        FString Letter = Parts(Gun)[1];
        return Letter == "L" ? EArchetypeSize::Light : (Letter == "M" ? EArchetypeSize::Medium : EArchetypeSize::Heavy);
    }

    bool Has(int32 Guns, int32 Gun)
    {
        return (Guns & (1 << Gun)) != 0;
    }

    int32 MaskOf(const FString&in Cell, int32 Column)
    {
        int32 Guns = 0;
        for (int32 Gun = 0; Gun < Count; Gun++)
        {
            if (Parts(Gun)[Column] == Cell)
                Guns = Guns | (1 << Gun);
        }
        return Guns;
    }

    // In the order of the buttons: automatics, semi-autos, bursts, precision, close range, everything.
    int32 Preset(int32 Index)
    {
        if (Index == 0)
            return MaskOf("A", 2);
        if (Index == 1)
            return MaskOf("S", 2);
        if (Index == 2)
            return MaskOf("B", 2);
        // SR-84, LH1, R .357, CB-01, Pike-556, BFR Titan
        if (Index == 3)
            return (1 << 2) | (1 << 5) | (1 << 8) | (1 << 11) | (1 << 13) | (1 << 16);
        // V9S, 93R, M11, XP-54, P90, .50 Akimbo
        if (Index == 4)
            return (1 << 0) | (1 << 1) | (1 << 3) | (1 << 4) | (1 << 10) | (1 << 19);
        return All;
    }

    UDiscoveryItemCardDataAsset CardOf(int32 Gun)
    {
        FString Name = "DA_ItemCard_" + Parts(Gun)[0];
        for (UDiscoveryItemCardDataAsset Card : ItemSubsystem::Get().GetAllItemCards())
        {
            if (Card != nullptr && Card.GetName().ToString() == Name)
                return Card;
        }
        return nullptr;
    }

    // Always below Kinds.
    int32 IndexOf(const UDiscoveryItemCardDataAsset Card)
    {
        if (Card == nullptr)
            return -1;
        for (int32 Gun = 0; Gun < Count; Gun++)
        {
            if (Card.GetName().ToString() == "DA_ItemCard_" + Parts(Gun)[0])
                return Gun;
        }
        return -1;
    }

    // One of these guns at random, with a specialization the player likes.
    FTFDuelsGear Pick(int32 Guns, int32 Specs)
    {
        TArray<int32> Choices;
        for (int32 Gun = 0; Gun < Count; Gun++)
        {
            if (Has(Guns, Gun))
                Choices.Add(Gun);
        }
        if (Choices.Num() == 0)
            return TFDuelsCore::RandomGear();
        int32 Gun = Choices[FMath::RandRange(0, Choices.Num() - 1)];
        FTFDuelsGear Gear;
        Gear.Size = SizeOf(Gun);
        Gear.Gun = CardOf(Gun);
        if (Gear.Gun.Get() == nullptr)
            return TFDuelsCore::RandomGear();
        Gear.Spec = TFDuelsCore::RandomSpec(Gear.Size, Specs);
        return Gear;
    }

    // No choice at all, or everything: leaves the pick to the opponent.
    bool HasPreference(const FTFDuelsSettings&in Settings)
    {
        return Settings.Guns != 0 && Settings.Guns != All;
    }

    // For players without a preference: any class, then any gun of it.
    FTFDuelsGear PickFor(const FTFDuelsSettings&in Settings)
    {
        if (HasPreference(Settings))
            return Pick(Settings.Guns, Settings.Specs);
        FTFDuelsGear Gear = TFDuelsCore::RandomGear();
        Gear.Spec = TFDuelsCore::RandomSpec(Gear.Size, Settings.Specs);
        return Gear;
    }

    // Both players get the same gun. They take turns: whoever chose longest ago chooses now.
    void PickShared(int32 A, int32 B)
    {
        FTFDuelsFighter& One = TFDuelsCore::State().Fighters[A];
        FTFDuelsFighter& Two = TFDuelsCore::State().Fighters[B];
        bool bOne = HasPreference(One.Settings);
        bool bTwo = HasPreference(Two.Settings);
        // With only one of them having picked guns, a random round now and then keeps it varied for
        // the other. With both, every round is somebody's pick.
        if ((!bOne && !bTwo) || (bOne != bTwo && TFDuelsCore::Chance(RandomShare)))
        {
            One.Gear = TFDuelsCore::RandomGear();
            Two.Gear = One.Gear;
            One.Pick = "RANDOM";
            Two.Pick = "RANDOM";
            return;
        }
        bool bFirst = bOne;
        if (bOne && bTwo)
            bFirst = One.LastPick == Two.LastPick ? TFDuelsCore::Chance(0.5) : One.LastPick < Two.LastPick;
        FTFDuelsFighter& Chooser = bFirst ? One : Two;
        FTFDuelsFighter& Other = bFirst ? Two : One;
        UTFDuelsCoreState Match = TFDuelsCore::State();
        Match.Picks++;
        Chooser.LastPick = Match.Picks;
        Chooser.Gear = PickFor(Chooser.Settings);
        Other.Gear = Chooser.Gear;
        Chooser.Pick = "YOUR PICK";
        Other.Pick = "THEIR PICK";
    }

    FString Write(const FTFDuelsSettings&in Settings)
    {
        FString Text;
        Text.Append(Settings.Guns);
        Text += ";";
        Text.Append(Settings.Specs);
        Text += ";";
        Text.Append(Settings.Accuracy);
        Text += ";";
        Text.Append(Settings.Moves);
        Text += ";";
        Text.Append(Settings.Distance);
        Text += ";";
        Text.Append(Settings.Jumps);
        Text += ";";
        Text.Append(Settings.Health);
        Text += ";";
        Text.Append(Settings.Size);
        Text += ";";
        Text.Append(Settings.Mods);
        Text += ";";
        Text.Append(Settings.Wins);
        // How many guns there were to choose from.
        Text += ";";
        Text.Append(Count);
        return Text;
    }

    // Comes from players' computers, so nothing in it is trusted.
    bool Read(const FString&in Text, FTFDuelsSettings&out Settings)
    {
        Settings = FTFDuelsSettings();
        if (Text.Len() > 80)
            return false;
        TArray<FString> Cells;
        Text.ParseIntoArray(Cells, ";", true);
        // Eight in files saved before there were modifiers, ten before there was a lightning gun.
        if (Cells.Num() != 8 && Cells.Num() != 10 && Cells.Num() != 11)
            return false;
        Settings.Guns = String::Conv_StringToInt(Cells[0]) & All;
        // Whoever had chosen every gun there was still wants every gun.
        int32 Known = Cells.Num() < 11 ? 20 : FMath::Clamp(String::Conv_StringToInt(Cells[10]), 20, Count);
        if (Settings.Guns == (1 << Known) - 1)
            Settings.Guns = All;
        Settings.Specs = String::Conv_StringToInt(Cells[1]) & 3;
        Settings.Accuracy = FMath::Clamp(String::Conv_StringToInt(Cells[2]), 0, 90);
        Settings.Moves = FMath::Clamp(String::Conv_StringToInt(Cells[3]), 0, 3);
        Settings.Distance = FMath::Clamp(String::Conv_StringToInt(Cells[4]), 0, 3);
        Settings.Jumps = FMath::Clamp(String::Conv_StringToInt(Cells[5]), 0, 1);
        Settings.Health = FMath::Clamp(String::Conv_StringToInt(Cells[6]), 0, 3);
        Settings.Size = FMath::Clamp(String::Conv_StringToInt(Cells[7]), 0, 3);
        if (Cells.Num() >= 10)
        {
            Settings.Mods = String::Conv_StringToInt(Cells[8]) & TFDuelsMods::All;
            Settings.Wins = FMath::Clamp(String::Conv_StringToInt(Cells[9]), 0, 3);
        }
        return true;
    }
}
