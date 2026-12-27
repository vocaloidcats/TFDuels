# The screens of TFDuels, see ui/kit.py. The texts that change come from TFDuelsCore.as (the Tab
# board) and TFDuelsMenu.as (everything else).
import sys; sys.path.insert(0,"ui")
from kit import *
def out(name,ch,parent="TFDuelsWidget"): save("TFDuels",name,ch,parent)
def tile(kind,i,last,style,name=""): return box(f"{kind}{i}",col(f"{kind}Box{i}",[text(f"{kind}Value{i}",style,"W100","-",slot=below(9)),text(f"{kind}Name{i}","SO16","W75",name)]),pad(14,14,8,13),"W10",slot=hs(1,pad(0,0,0 if last else 6,0),"VAlign_Fill"))

# ---- Tab: arenas on the left, stats on the right ----
left=[text("Title","SA48","W100","ARENAS",slot=below(22))]
for i in range(1,13):
    number=box(f"Digit{i}",text(f"Number{i}","SA24","W100",str(i),"Center"),pad(0,13),"W10",slot=hs(.12,None,"VAlign_Fill"))
    line=row(f"Line{i}",[text(f"Left{i}","SO20B","W100","","Right",hs(1)),text(f"LeftResult{i}","SA16","W50","","Center",hs(.32)),text(f"Vs{i}","SA16","W50","VS","Center",hs(.16)),text(f"RightResult{i}","SA16","W50","","Center",hs(.32)),text(f"Right{i}","SO20B","W100",slot=hs(1))])
    left.append(row(f"Row{i}",[number,box(f"Fight{i}",line,pad(14,13),"W5",slot=hs(1,None,"VAlign_Fill"))],below(6)))
left.append(text("NoArenas","SO16","W75","Nobody is fighting right now.",slot=below(8)))
for name in ("Waiting","Resting"):
    left.append(row(name+"Line",[size(name+"Size",text(name+"Title","SA16","W50",name.upper()),84,slot=hs(0)),text(name+"Names","SO16","W90",slot=hs(1))],below(0,12)))
left.append(text("NetTitle","SA20","W100","YOUR CONNECTION",slot=below(12,28)))
left.append(row("NetLine",[tile("Net",i,i==5,"SA24",n) for i,n in enumerate(("Ping","Loss in","Loss out","Jitter","Server rate"),1)]))
right=[text("StatsTitle","SA48","W100","YOUR STATS",slot=below(22))]
NAMES=["Win rate","Best streak","Fastest win","Highest arena","Accuracy","Headshots","Damage dealt","Damage taken"]
for r in range(2): right.append(row(f"Tiles{r+1}",[tile("Tile",r*4+c+1,c==3,"SA32",NAMES[r*4+c]) for c in range(4)],below(6)))
right.append(text("TableTitle","SA20","W100","ALL PLAYERS",slot=below(12,22)))
WIDE=[2.1,.45,.45,.75,.95,1.1,.9,.6,.7,1.1]
def cells(prefix,style,color,texts=None): return [text(f"{prefix}Cell{c+1}",style,color,texts[c] if texts else "","Left" if c==0 else "Right",hs(w)) for c,w in enumerate(WIDE)]
right.append(row("Head",cells("Head","SO16","W50",["Player","W","L","Streak","Accuracy","Headshots","Damage","Ping","Loss","Input"]),{"Padding":pad(14,0,14,10)}))
for i in range(1,13): right.append(box(f"Player{i}",row(f"PlayerLine{i}",cells(f"Player{i}","SO16B","W90")),pad(14,10),"W5",slot=below(4)))
halves=row("Halves",[col("ArenaHalf",left,hs(1,pad(0,0,32,0),"VAlign_Top")),col("StatsHalf",right,hs(1,pad(32,0,0,0),"VAlign_Top"))])
board=box("Board",halves,pad(EDGE+22,72,EDGE+22,30),"K90","0",v="VAlign_Fill"); board["slot"]={"properties":full()}
out("WBP_ArenaBoard",[board],"TFDuelsBoardWidget")

# ---- Top left corner, always there ----
lines=[row("KeysTop",[text("KeysHead","SA20","Y100",slot=hs(0,pad(0,0,18,0))),text("KeysScore","SA20","W100","","Right",hs(1))],below(12))]
for i in range(6): lines.append(row(f"KeyLine{i}",[size(f"KeySize{i}",cap(f"Key{i}","",{"HorizontalAlignment":"HAlign_Left"}),64,slot=hs(0)),text(f"Meaning{i}","SO16","W100",slot=hs(0))],below(5)))
lines.append(col("KeysRound",[rule("KeysRule","W10",1,below(12,7)),row("KeysVersusLine",[text("KeysVersus","SO16B","W100",slot=hs(0,pad(0,0,8,0))),text("KeysDevice","SO16","W50",slot=hs(0))],below(9)),row("KeysGunLine",[text("KeysGun","SO16B","W100",slot=hs(0,pad(0,0,8,0))),text("KeysPick","SO16","W50",slot=hs(0))],below(4))]))
lines.append(col("KeysMods",[text("RuleName","SA16","Y100",slot=below(0,7)),text("RuleNote","SO16","W100",slot=below(0,8))],below(4)))
k=box("Keys",col("KeysList",lines),pad(16,16,20,12),"K50"); k["slot"]={"properties":at(0,0,EDGE,40,0,0)}; out("WBP_Keys",[k])

# ---- Bottom centre, a few seconds after a duel, with the rematch in it ----
FACTS=[1.5,1,1,1]
def facts(name,first,color,back):
    cells=[text(f"{name}Name","SO16B",color,first,slot=hs(FACTS[0]))]+[text(f"{name}Value{k}","SA24",color,"-","Right",hs(w)) for k,w in enumerate(FACTS[1:],1)]
    return box(name,row(name+"Line",cells),pad(14,12),back,slot=below(4))
who=size("SummaryWho",col("SummaryWords",[text("SummaryTitle","SA48","Y100",slot=below(16)),text("SummaryName","SO16B","W100",slot=below(9)),text("SummaryDevice","SO16","W75",slot=below(9)),text("SummaryGun","SO16","W75")]),230,slot=hs(0,pad(4,0,16,0)))
heads=row("FactHead",[text(f"FactHead{k}","SO16","W50",n,"Left" if k==0 else "Right",hs(w)) for k,(n,w) in enumerate(zip((" ","Damage","Accuracy","Headshots"),FACTS))],{"Padding":pad(14,2,14,9)})
result=row("SummaryTop",[who,col("SummaryFacts",[heads,facts("Mine","You","W100","W10"),facts("Theirs","","W75","W5")],hs(1))],{"Padding":pad(16,16,16,12)})
again=col("Rematch",[row("RematchLine",[box("RematchKeyBox",text("RematchKey","SA24","K100","F6","Center"),pad(20,13),"Y100","0",slot=hs(0,None,"VAlign_Fill")),text("RematchTitle","SA20","W100",slot=hs(0,pad(18,15,14,15))),text("RematchNote","SO16","W75",slot=hs(1))]),
    size("RematchBarSize",image("RematchBar","Y100","0",props={"RenderTransformPivot":{"X":0,"Y":.5}}),None,3)])
s_=box("Summary",col("SummaryList",[result,box("RematchBox",again,pad(0),"W10","0")]),pad(0),"K75"); out("WBP_Summary",[size("SummarySize",s_,780,slot=at(.5,1,0,-20,.5,1))])

# ---- Bottom centre: challenges ----
line=row("CardLine",[box("CardKeyBox",text("CardKey","SA24","K100","F6","Center"),pad(18,18),"Y100","0",slot=hs(0,None,"VAlign_Fill")),col("CardWords",[text("CardTitle","SA16","W75"),text("CardName","SO20B","W100",slot=below(0,9))],hs(1,pad(16,14,20,14)))])
bar=size("CardBarSize",image("CardBar","Y100","0",props={"RenderTransformPivot":{"X":0,"Y":.5}}),None,3)
c=box("Card",col("CardList",[line,bar]),pad(0),"K75"); out("WBP_Card",[size("CardSize",c,380,slot=at(.5,1,0,-20,.5,1))])

# ---- The menu ----
def big(name,s,t=16): return button(name,s,pad(26,17),below(0,t),kind="main",style="SA24")
guns=open("TFDuels/Script/TFDuelsGuns.as").read().split('List = "')[1].split('"')[0].split(",")
cols=[]
for k,(l,name) in enumerate(zip("LMH",("LIGHT","MEDIUM","HEAVY"))):
    mine=[i for i,g in enumerate(guns) if g.split()[1]==l]
    head=row(f"ClassLine{k}",[text(f"ClassName{k}","SA20","W100",name,slot=hs(0,pad(0,0,10,0))),text(f"ClassCount{k}","SO16","W50",slot=hs(1)),button(f"Class{k}","ALL",pad(14,8),hs(0),style="SA16")],below(10))
    cols.append(col(f"Column{k}",[head]+[button(f"Gun{i}","",pad(14,11),below(5),"Left") for i in mine],hs(1,pad(0,0,0 if k==2 else 14,0),"VAlign_Top")))
PRESETS=["AUTOMATICS","SEMI-AUTOS","BURSTS","PRECISION","CLOSE RANGE","EVERYTHING"]
weapons=col("Page0",[*heading("Weapons","GUNS YOU LIKE"," "),row("Presets",[button(f"Preset{i}",s,pad(6,12),hs(1,pad(0,0,0 if i==5 else 6,0)),style="SA16") for i,s in enumerate(PRESETS)],below(22)),row("Columns",cols,below(10)),
    option(8,"Light ability","Both or none: either can come up.",["DASH","GRAPPLE"],0)])
OPTIONS=[("Accuracy in %","At 0 it holds fire.",[str(i*10) for i in range(10)]),("Movement","",["STANDS STILL","SLOW","NORMAL","FAST"]),("Jumping and crouching","",["OFF","ON"]),("Distance","How far away it keeps.",["ANY","CLOSE","MEDIUM","FAR"]),
    ("Health","",["HALF","NORMAL","DOUBLE","4 TIMES"]),("Class","",["SAME AS YOU","LIGHT","MEDIUM","HEAVY"])]
bot=col("Page1",[*heading("Bot","PRACTICE BOT","You always get the guns you picked under WEAPONS. Pick a single gun to keep it."),*[option(i,*o) for i,o in enumerate(OPTIONS)],big("Fight","FIGHT THE BOT"),text("FightNote","SO16","W75","","Center",below(0,14))])
LENGTH=("First to","Wins needed in challenges you send.",["3","5","7","10"])
people=[*heading("Players","CHALLENGE A PLAYER","They have a few seconds to accept, then you both choose round modifiers."),option(7,*LENGTH,16),text("NoPlayers","SO16","W75","Nobody else is here right now.",slot=below(0,6))]
for i in range(11): people.append(box(f"Person{i}",row(f"PersonLine{i}",[text(f"PersonName{i}","SO20B","W100",slot=hs(1.3)),text(f"PersonState{i}","SO16","W75",slot=hs(.8)),text(f"PersonDevice{i}","SO16","W75",slot=hs(.6)),button(f"Ask{i}","CHALLENGE",pad(18,9),hs(0),style="SA16")]),pad(16,5,5,5),"W5",slot=below(4)))
own=[*heading("Own","YOUR ALL-TIME STATS","Only duels against other players count.")]
ALL=["Wins","Losses","Win rate","Accuracy","Headshots","Best streak"]
for r in range(2): own.append(row(f"OwnTiles{r}",[tile("Own",i,i%3==2,"SA32",ALL[i]) for i in range(r*3,r*3+3)],below(6)))
G=[1.8,.7,.8,.9]; L=[2,.6,.7,.95,.75]
def lines(name,wide,n): return [table(f"{name}Row{i}",wide,pad(12,9),back="W5" if i%2==0 else "-",slot=below(2)) for i in range(n)]
own+=[table("GunHead",G,pad(12,8),"SO16","W50",slot=below(2,12)),*lines("Gun",G,8)]
lead=[*heading("Leaders","ALL-TIME TOP 10","Everybody who played on this server."),text("NoLeaders","SO16","W75","No duels yet."),table("LeadHead",L,pad(12,8),"SO16","W50",slot=below(2)),*lines("Lead",L,10)]
stats=col("Page3",[row("StatHalves",[col("OwnHalf",own,hs(1,pad(0,0,18,0),"VAlign_Top")),col("LeadHalf",lead,hs(1,pad(18,0,0,0),"VAlign_Top"))])])
m=open("TFDuels/Script/TFDuelsMods.as").read(); names=m.split('Names = "')[1].split('"')[0].split("|"); notes=m.split('Notes = "')[1].split('"')[0].split("|")
def mod(i):
    b=box(f"Mod{i}",row(f"ModLine{i}",[col(f"ModWords{i}",[text(f"Mod{i}Text","SA20","W100",names[i],slot=below(9)),text(f"Mod{i}Note","SO16","W75",notes[i])],hs(1)),text(f"Mod{i}Tag","SA16","Y100","","Right",hs(0,pad(10,0,0,0)))]),pad(16,12,14,12),"W10",slot=hs(1,pad(0,0,0 if i%2 else 6,0),"VAlign_Fill"))
    b["children"].append(click(f"Mod{i}")); return b
mods=col("Page4",[*heading("Mods","ROUND MODIFIERS","One round in five gets one that you both picked. With nothing in common, one in ten gets one that only one of you picked."),
    *[row(f"ModRow{r}",[mod(r*2),mod(r*2+1)],below(6)) for r in range(6)],
    row("ModsBottom",[button("Surprise","SURPRISE ME",pad(18,11),hs(0,pad(0,0,6,0)),style="SA16"),button("Clear","CLEAR ALL",pad(18,11),hs(0,pad(0,0,16,0)),style="SA16"),text("ModsPairs","SO16","W75","Against the bot, every round gets one of your picks.",slot=hs(1))],below(12,8)),
    option(6,*LENGTH,0),big("Ready","PRESS WHEN READY",12),text("ReadyNote","SO16","W75","","Center",below(0,14))])
out("WBP_Menu",menu("TFDUELS",[(0,"WEAPONS"),(4,"MODIFIERS"),(1,"BOT"),(2,"PLAYERS"),(3,"STATS")],[weapons,bot,col("Page2",people),stats,mods],extra=[button("Voices","COMMENTATORS: MUTED",pad(14,10),hs(0,pad(0,0,10,0)),style="SA16")]))
if __name__=="__main__":
    finish("TFDuels"); print("made,",len(guns),"guns")
