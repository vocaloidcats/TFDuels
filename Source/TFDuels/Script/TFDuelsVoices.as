// The button in the menu that mutes the commentators and the announcer. Only on the player's own
// PC: it is saved there, and the server never hears of it. Their voices belong to the player's
// controller, while those of players and bots belong to a body, so everybody else can still be heard.
class UTFDuelsVoicesState : UObject
{
    bool bMuted = false;
}

namespace TFDuelsVoices
{
    UTFDuelsVoicesState State()
    {
        return Cast<UTFDuelsVoicesState>(UTFDuelsVoicesState.GetDefaultObject());
    }

    void Load()
    {
        FString Text;
        State().bMuted = RD_ModStorage::ReadText("voices.txt", Text) && Text.StartsWith("muted");
    }

    void Switch(APlayerController Local)
    {
        UTFDuelsVoicesState Now = State();
        Now.bMuted = !Now.bMuted;
        RD_ModStorage::WriteText("voices.txt", Now.bMuted ? "muted" : "on");
        Hush(Local);
    }

    bool IsMuted(const UDialogueSMSpeakerComponent Voice)
    {
        return State().bMuted && Voice != nullptr && Cast<APlayerController>(Voice.GetOwner()) != nullptr && TFDuelsCore::IsHere(Voice.GetWorld());
    }

    // The game asks this before it picks somebody to say a line.
    //@HookPostfix(UDialogueSMSpeakerComponent::IsValidForSpeaking)
    void AfterIsValid(const UDialogueSMSpeakerComponent __instance, bool&inout __result)
    {
        if (__result && IsMuted(__instance))
            __result = false;
    }

    // Some lines are played without asking. All of them come through here.
    //@HookPrefix(UDialogueSMSpeakerComponent::PlayDialogue)
    bool BeforePlay(UDialogueSMSpeakerComponent __instance, bool&inout __result)
    {
        if (!IsMuted(__instance))
            return true;
        __result = false;
        return false;
    }

    // Cuts off a line that is being said when the player presses the button.
    void Hush(APlayerController Local)
    {
        TArray<UDialogueSMSpeakerComponent> Voices = Local.GetComponentsByClass(UDialogueSMSpeakerComponent);
        for (int32 Index = 0; Index < Voices.Num(); Index++)
        {
            if (Voices[Index] != nullptr && Voices[Index].IsTalking() && IsMuted(Voices[Index]))
                Voices[Index].StopDialogue();
        }
    }
}
