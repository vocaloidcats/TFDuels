// All-time stats, kept on the server in Discovery/Saved/ModData/Server/TFDuels/stats.txt.
// Only duels between two people count. One line per player, cells separated by tabs.

struct FTFDuelsRecord
{
    FString Account;
    FString Name;
    int32 Wins = 0;
    int32 Losses = 0;
    int32 Streak = 0;
    int32 BestStreak = 0;
    int32 Shots = 0;
    int32 Hits = 0;
    int32 DamageEvents = 0;
    int32 Headshots = 0;
    int32 Dealt = 0;
    int32 Taken = 0;
    // Tenths of a second, 0 = none yet
    int32 Fastest = 0;
    // Four numbers per gun of TFDuelsGuns::List: wins, losses, shots, hits.
    TArray<int32> Guns;
}

class UTFDuelsRecordsState : UObject
{
    TArray<FTFDuelsRecord> Records;
    bool bLoaded = false;
    bool bChanged = false;
    // Goes up whenever something changes.
    int32 Version = 1;
    float64 NextSave = 0.0;
    FString Leaders;
    int32 LeadersVersion = 0;
}

namespace TFDuelsRecords
{
    const FString File = "stats.txt";
    const int32 BaseCells = 13;

    UTFDuelsRecordsState State()
    {
        return UTFDuelsRecordsState.GetDefaultObject();
    }

    int32 Find(const FString&in Account)
    {
        UTFDuelsRecordsState All = State();
        for (int32 Index = 0; Index < All.Records.Num(); Index++)
        {
            if (All.Records[Index].Account == Account)
                return Index;
        }
        return -1;
    }

    FString Line(const FTFDuelsRecord&in Entry)
    {
        FString Text = Entry.Account + "\t" + Entry.Name;
        TFDuelsBoard::AddCell(Text, Entry.Wins);
        TFDuelsBoard::AddCell(Text, Entry.Losses);
        TFDuelsBoard::AddCell(Text, Entry.Streak);
        TFDuelsBoard::AddCell(Text, Entry.BestStreak);
        TFDuelsBoard::AddCell(Text, Entry.Shots);
        TFDuelsBoard::AddCell(Text, Entry.Hits);
        TFDuelsBoard::AddCell(Text, Entry.DamageEvents);
        TFDuelsBoard::AddCell(Text, Entry.Headshots);
        TFDuelsBoard::AddCell(Text, Entry.Dealt);
        TFDuelsBoard::AddCell(Text, Entry.Taken);
        TFDuelsBoard::AddCell(Text, Entry.Fastest);
        for (int32 Value : Entry.Guns)
            TFDuelsBoard::AddCell(Text, Value);
        return Text;
    }

    void Load()
    {
        UTFDuelsRecordsState All = State();
        if (All.bLoaded)
            return;
        All.bLoaded = true;
        FString Text;
        if (!RD_ModStorage::ReadText(File, Text))
            return;
        TArray<FString> Lines;
        Text.ParseIntoArray(Lines, "\n", true);
        for (const FString& Row : Lines)
        {
            TArray<FString> Cells;
            Row.ParseIntoArray(Cells, "\t", true);
            if (Cells.Num() < BaseCells)
                continue;
            FTFDuelsRecord Entry;
            Entry.Account = Cells[0];
            Entry.Name = Cells[1];
            Entry.Wins = String::Conv_StringToInt(Cells[2]);
            Entry.Losses = String::Conv_StringToInt(Cells[3]);
            Entry.Streak = String::Conv_StringToInt(Cells[4]);
            Entry.BestStreak = String::Conv_StringToInt(Cells[5]);
            Entry.Shots = String::Conv_StringToInt(Cells[6]);
            Entry.Hits = String::Conv_StringToInt(Cells[7]);
            Entry.DamageEvents = String::Conv_StringToInt(Cells[8]);
            Entry.Headshots = String::Conv_StringToInt(Cells[9]);
            Entry.Dealt = String::Conv_StringToInt(Cells[10]);
            Entry.Taken = String::Conv_StringToInt(Cells[11]);
            Entry.Fastest = String::Conv_StringToInt(Cells[12]);
            for (int32 Cell = BaseCells; Cell < Cells.Num(); Cell++)
                Entry.Guns.Add(String::Conv_StringToInt(Cells[Cell]));
            Entry.Guns.SetNum(TFDuelsGuns::Kinds * 4);
            All.Records.Add(Entry);
        }
        FString Done = "[TFDuels] Stats loaded, players: ";
        Done.Append(All.Records.Num());
        Log(Done);
    }

    // Called all the time; writes at most every ten seconds.
    void Save()
    {
        UTFDuelsRecordsState All = State();
        float64 Now = Gameplay::GetRealTimeSeconds();
        if (!All.bChanged || (Now < All.NextSave && All.NextSave - Now < 20.0))
            return;
        All.NextSave = Now + 10.0;
        FString Text;
        for (const FTFDuelsRecord& Entry : All.Records)
            Text += Line(Entry) + "\n";
        if (RD_ModStorage::WriteText(File, Text))
            All.bChanged = false;
        else
            Error("[TFDuels] Could not save the stats.");
    }

    void Touch()
    {
        State().bChanged = true;
        State().Version++;
    }

    // One finished duel, from the numbers of that round.
    void AddDuel(int32 Fighter, bool bWon, float64 Seconds)
    {
        FTFDuelsFighter& Player = TFDuelsCore::State().Fighters[Fighter];
        if (Player.Account.IsEmpty())
            return;
        Load();
        UTFDuelsRecordsState All = State();
        int32 Index = Find(Player.Account);
        if (Index < 0)
        {
            FTFDuelsRecord Fresh;
            Fresh.Account = Player.Account;
            Fresh.Guns.SetNum(TFDuelsGuns::Kinds * 4);
            All.Records.Add(Fresh);
            Index = All.Records.Num() - 1;
        }
        FTFDuelsRecord& Entry = All.Records[Index];
        Entry.Name = TFDuelsBoard::CleanName(TFDuelsCore::PlayerOf(Player.Controller.Get()));
        if (bWon)
        {
            Entry.Wins++;
            Entry.Streak++;
            Entry.BestStreak = FMath::Max(Entry.BestStreak, Entry.Streak);
            int32 Tenths = FMath::Max(1, FMath::RoundToInt(Seconds * 10.0));
            if (Seconds > 0.0 && (Entry.Fastest == 0 || Tenths < Entry.Fastest))
                Entry.Fastest = Tenths;
        }
        else
        {
            Entry.Losses++;
            Entry.Streak = 0;
        }
        Entry.Shots += Player.Now.Shots;
        Entry.Hits += Player.Now.Hits;
        Entry.DamageEvents += Player.Now.DamageEvents;
        Entry.Headshots += Player.Now.Headshots;
        Entry.Dealt += FMath::RoundToInt(Player.Now.DamageDealt);
        Entry.Taken += FMath::RoundToInt(Player.Now.DamageTaken);
        int32 Gun = TFDuelsGuns::IndexOf(Player.Gear.Gun.Get());
        if (Gun >= 0)
        {
            Entry.Guns[Gun * 4 + (bWon ? 0 : 1)] += 1;
            Entry.Guns[Gun * 4 + 2] += Player.Now.Shots;
            Entry.Guns[Gun * 4 + 3] += Player.Now.Hits;
        }
        Player.bRecordChanged = true;
        Touch();
    }

    // Forgets one player's stats, or with an empty account everybody's. Also clears what the
    // scoreboard shows now. Returns how many players had stats.
    int32 Reset(const FString&in Account)
    {
        Load();
        UTFDuelsRecordsState All = State();
        int32 Before = All.Records.Num();
        for (int32 Index = All.Records.Num() - 1; Index >= 0; Index--)
        {
            if (Account.IsEmpty() || All.Records[Index].Account == Account)
                All.Records.RemoveAt(Index);
        }
        for (FTFDuelsFighter& Fighter : TFDuelsCore::State().Fighters)
        {
            if (!Account.IsEmpty() && Fighter.Account != Account)
                continue;
            Fighter.Stats = FTFDuelsStats();
            Fighter.Practice = FTFDuelsStats();
            Fighter.Now = FTFDuelsStats();
            Fighter.bRecordChanged = true;
        }
        // Save at once, a restart must not bring them back.
        State().NextSave = 0.0;
        Touch();
        return Before - All.Records.Num();
    }

    // The ten best: most wins, then the better win rate.
    const FString& Leaders()
    {
        UTFDuelsRecordsState All = State();
        if (All.LeadersVersion == All.Version)
            return All.Leaders;
        All.LeadersVersion = All.Version;
        TArray<int32> Order;
        for (int32 Index = 0; Index < All.Records.Num(); Index++)
        {
            const FTFDuelsRecord& Entry = All.Records[Index];
            int32 Place = 0;
            while (Place < Order.Num() && (All.Records[Order[Place]].Wins > Entry.Wins || (All.Records[Order[Place]].Wins == Entry.Wins && All.Records[Order[Place]].Losses <= Entry.Losses)))
                Place++;
            if (Place >= 10)
                continue;
            Order.Insert(Index, Place);
            if (Order.Num() > 10)
                Order.RemoveAt(10);
        }
        All.Leaders = "";
        for (int32 Index : Order)
        {
            const FTFDuelsRecord& Entry = All.Records[Index];
            All.Leaders += Entry.Name;
            TFDuelsBoard::AddCell(All.Leaders, Entry.Wins);
            TFDuelsBoard::AddCell(All.Leaders, Entry.Losses);
            TFDuelsBoard::AddCell(All.Leaders, TFDuelsBoard::Percent(Entry.Hits, Entry.Shots));
            TFDuelsBoard::AddCell(All.Leaders, Entry.BestStreak);
            All.Leaders += "\n";
        }
        return All.Leaders;
    }

    // What a player's own game shows: their line without the account.
    FString Own(const FString&in Account)
    {
        int32 Index = Account.IsEmpty() ? -1 : Find(Account);
        if (Index < 0)
            return "";
        FString Head;
        FString Rest;
        Line(State().Records[Index]).Split("\t", Head, Rest);
        return Rest;
    }
}
