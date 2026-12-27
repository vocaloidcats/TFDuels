"""Writes the lightning gun of TFDuels into TFDuels/Assets: the gun, the beam, its hum and all data files.
make_gun.py has to run first: it makes the gun's shape and textures out of gun/gun.fbx. Run in TFMods."""
import json, math, random, struct, wave, zlib
A = "TFDuels/Assets/"; P = "/TFDuels/Lightning/"
AMMO, RATE, DAMAGE, RANGE = 200, 1200.0, 10.0, 2500.0

def glb(name, prims, skin=False):
    """prims: (points, normals, uvs, indices) in glTF axes and metres."""
    pos, nrm, uv, idx = prims
    parts = [(b"".join(struct.pack("<3f", *p) for p in pos), 5126, len(pos), "VEC3"), (b"".join(struct.pack("<3f", *p) for p in nrm), 5126, len(pos), "VEC3"),
             (b"".join(struct.pack("<2f", *p) for p in uv), 5126, len(pos), "VEC2"), (struct.pack("<%dI" % len(idx), *idx), 5125, len(idx), "SCALAR")]
    att = {"POSITION": 0, "NORMAL": 1, "TEXCOORD_0": 2}
    g = {"asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"name": name, "mesh": 0}], "materials": [{"name": name}]}
    if skin:
        att.update(JOINTS_0=4, WEIGHTS_0=5)
        parts += [(bytes(4*len(pos)), 5121, len(pos), "VEC4"), (struct.pack("<4f", 1, 0, 0, 0)*len(pos), 5126, len(pos), "VEC4"),
                  (struct.pack("<16f", *[1.0 if i % 5 == 0 else 0.0 for i in range(16)]), 5126, 1, "MAT4")]
        g["nodes"] = [{"name": "weapon_root"}, {"name": name, "mesh": 0, "skin": 0}]; g["scenes"] = [{"nodes": [0, 1]}]
        g["skins"] = [{"inverseBindMatrices": 6, "joints": [0], "skeleton": 0}]
    blob, views, acc = b"", [], []
    for i, (b, ct, n, ty) in enumerate(parts):
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(b)}); blob += b + b"\0"*(-len(b) % 4)
        acc.append({"bufferView": i, "componentType": ct, "count": n, "type": ty})
    acc[0].update(min=[min(p[i] for p in pos) for i in range(3)], max=[max(p[i] for p in pos) for i in range(3)])
    g.update(meshes=[{"name": name, "primitives": [{"attributes": att, "indices": 3, "material": 0}]}], buffers=[{"byteLength": len(blob)}], bufferViews=views, accessors=acc)
    j = json.dumps(g).encode(); j += b" "*(-len(j) % 4)
    open(A+name+".glb", "wb").write(struct.pack("<4sII", b"glTF", 2, 28+len(j)+len(blob)) + struct.pack("<I4s", len(j), b"JSON") + j + struct.pack("<I4s", len(blob), b"BIN\0") + blob)

# The gun twice: in the hands of others (the hand at the origin, 46 cm long), and smaller for the
# player's own screen, so close to the eyes that it never reaches into a wall.
g = json.load(open("gun/shape.json"))
def gun(name, k, up, front, skin): glb(name, ([(x*k, (y+up)*k, (z+front)*k) for x, y, z in g["pts"]], g["nrm"], g["uv"], g["idx"]), skin)
gun("SK_LightningGun", .15, .5, .3, True); gun("SM_LightningGun", .0975, 0, 0, False)

pos, nrm, uv, idx = [], [], [], []   # the beam: three crossed ribbons, one metre long, stretched in the game
for a in (0, 60, 120):
    c, s = math.cos(math.radians(a)), math.sin(math.radians(a)); b = len(pos)
    for z, w in ((0,-1),(1,-1),(1,1),(0,1)): pos.append((c*w*.09, s*w*.09, float(z))); nrm.append((-s, c, 0.0)); uv.append((float(z), (w+1)/2))
    idx += [b, b+1, b+2, b, b+2, b+3]
glb("SM_LightningBeam", (pos, nrm, uv, idx))

# ---- Icon: a lightning bolt ----
W, H, SS = 512, 256, 3
BOLT = [(292, 18), (188, 142), (246, 142), (218, 238), (326, 108), (264, 108)]
def inside(x, y):
    hit = False
    for (x1, y1), (x2, y2) in zip(BOLT, BOLT[1:]+BOLT[:1]):
        if (y1 > y) != (y2 > y) and x < (x2-x1)*(y-y1)/(y2-y1)+x1: hit = not hit
    return hit
raw = b"".join(b"\0" + b"".join(bytes([255, 255, 255, 255*sum(inside(x+(i+.5)/SS, y+(j+.5)/SS) for i in range(SS) for j in range(SS))//(SS*SS)]) for x in range(W)) for y in range(H))
chunk = lambda k, d: struct.pack(">I", len(d)) + k + d + struct.pack(">I", zlib.crc32(k+d))
open(A+"T_LightningGun.png", "wb").write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", W, H, 8, 6, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))

# ---- Hum: one second that repeats without a seam, because every part of it swings a whole number of times ----
random.seed(7); N = 44100
parts = [(60*k, .55/k, random.random()*6.28) for k in range(1, 9)] + [(121, .3, 0), (242, .16, 1)]
hiss = [(random.randint(1500, 7000), .018, random.random()*6.28) for _ in range(70)]
data = []
for i in range(N):
    t = 2*math.pi*i/N
    flutter = .65+.35*math.sin(20*t)*math.sin(7*t)
    data.append(sum(a*math.sin(f*t+p) for f, a, p in parts) + 1.7*flutter*sum(a*math.sin(f*t+p) for f, a, p in hiss))
top = max(abs(v) for v in data)
with wave.open(A+"S_LightningHum.wav", "wb") as w: w.setnchannels(1); w.setsampwidth(2); w.setframerate(N); w.writeframes(b"".join(struct.pack("<h", int(v/top*26000)) for v in data))

# ---- Data files ----
AS = "/Script/Angelscript."; P90 = "/Game/Discovery/Items/Firearms/SMGs/SMG_Medium_01/"
def ref(path, cls=None): r = {"$object": f"{path}.{path.split('/')[-1]}"}; return {**r, "class": cls} if cls else r
def save(name, d): json.dump(d, open(A+name+".json", "w", newline="\n"), indent=2)
def asset(name, cls, props=None, subs=None):
    d = {"kind": "dataAsset", "package": P+name, "class": AS+cls if "/" not in cls else cls}
    if subs: d["subobjects"] = [{"name": n, "class": AS+c, "properties": p} for n, c, p in subs]
    if props: d["properties"] = props
    save(name, d)
keep = lambda n: ref(P+n, AS+"PersistenceDataAsset")
for n in ("DA_Persistence_LightningGun", "DA_Persistence_LightningGun_Bucket", "DA_Persistence_Skin_LightningGun"): asset(n, "PersistenceDataAsset")
asset("DA_ItemCard_LightningGun", "DiscoveryItemCardDataAsset", {"PersistenceDataAsset": keep("DA_Persistence_LightningGun"), "Item": ref(P+"DA_Item_LightningGun"),
    "Attitude": ref("/Game/Discovery/Animation/Attitudes/DA_Attitude_Magnum357"), "DevelopmentAvailability": "UserFacing"})
asset("DA_Item_LightningGun", "DiscoveryItemDataAsset", {"ItemClass": AS+"WeaponItem", "ItemClassPendulum": AS+"WeaponItemPendulum",
    "ItemProperties": ref(P90+"DA_WeaponProperties_SMG_Medium_01", AS+"WeaponItemPropertiesDataAsset"),
    "ItemPropertiesPendulum": ref(P+"DA_WeaponPendulumProperties_LightningGun", AS+"WeaponPendulumPropertiesDataAsset"),
    "ItemCategory": "RangedWeapon", "UsebleByArchetypes": ["EArchetypeSize::Light", "EArchetypeSize::Medium", "EArchetypeSize::Heavy"], "BucketPersistenceDataAsset": keep("DA_Persistence_LightningGun_Bucket")})
asset("DA_Skin_LightningGun", "WeaponSkinDataAsset", {"WeaponVisual": f"{P}DA_LightningGun_Visuals.DA_LightningGun_Visuals", "PersistenceDataAsset": keep("DA_Persistence_Skin_LightningGun"),
    "DevelopmentAvailability": "UserFacing", "Rarity": "Legendary", "BelongsToItem": f"{P}DA_Item_LightningGun.DA_Item_LightningGun", "FrontendSortPriority": 0, "Tags": ["Online.Season.1"]})
asset("DA_LightningGun_Visuals", "WeaponVisualsDataAsset", {"BasePartSkeletalMesh": ref(P+"SK_LightningGun", "/Script/Engine.SkeletalMesh"), "bAllowCharms": False, "bRecievesDecals": False})
asset("DA_BoneMultiplier_LightningGun", "BoneMultiplierDataAsset")   # empty: a head counts like everything else
asset("DA_DamageFalloff_LightningGun", "WeaponDamageFalloffDataAsset", {"RemapDistanceRange": {"X": 100.0, "Y": RANGE}, "MinMaxMultiplierOverDistance": {"X": 1.0, "Y": 1.0}})
asset("DA_ProjectileProperties_LightningGun", "HitScanProjectilePropertiesDataAsset", {"MaxTravelDistance": RANGE, "HitscanTravelDistance": RANGE,
    "BallisticProjectileBehaviour": {"$class": AS+"BallisticMovementHitscanLineBehaviour"}, "DamageFalloff": ref(P+"DA_DamageFalloff_LightningGun", AS+"WeaponDamageFalloffDataAsset"),
    "ImpactImpulseStrength": 1.0, "BoneMultiplier": ref(P+"DA_BoneMultiplier_LightningGun", AS+"BoneMultiplierDataAsset"),
    "DamageExecutions": [{"TargetType": {"$class": AS+"DiscoveryHitscanTargetType"}, "DamageInstances": [{"Amount": DAMAGE, "DamageType": "Data.Damage.Normal"}, {"Amount": 2.0, "DamageType": "Data.Damage.Environmental"}]}]})
still = {"FireDispersionMultiplier": 0.0, "Dispersion": 0.0, "ZoomDispersionMultiplier": 0.0}
asset("DA_DispersionState_LightningGun", "DispersionStateDataAsset", {"Settings": {**{k: still for k in ("Crouching", "CrouchMoving", "Standing", "StandMoving", "Sprinting", "Uncontrollable")},
    "FireDispersionMax": 0.0, "MaxDispersion": 0.0, "MinDispersion": 0.0, "DispersionPopMax": 0.0}})   # the game needs one: no spread at all
asset("DA_WeaponPendulumProperties_LightningGun", "WeaponPendulumPropertiesDataAsset", {
    "FiringBehavior": {"$export": "Fire"}, "ReloadingBehavior": {"$export": "Reload"}, "AmmoConfiguration": {"$export": "Ammo"}, "ZoomingConfiguration": {"$export": "Zoom"},
    "bEnableCameraShake": False, "AimAssistCategory": "AimAssistCategory.AssaultRifles", "PropertyTags": ["Item.Property.Ranged"],
    "DefaultSkin": ref(P+"DA_Skin_LightningGun"), "UndeployTime": .23, "DeployTime": .23, "CrosshairTags": ["UI.Crosshair.SpreadCross"],
    "DefaultInstigatorSourceTag": "InstigatorSourceTag.Item.SMGs.SMG_Medium_01",
    "AnimationDataAsset": ref(P90+"DA_ItemAnimation_SMG_Medium_01", AS+"ItemAnimationDataAsset"),
    "ArchetypeAnimationBundle": ref("/Game/Discovery/Animation/ItemAnimationDataAssets/DA_AnimBundle_Archetype_Rifle", AS+"WeaponAnimationBundle"),
    "ItemAnimationBundle": ref(P90+"DA_AnimBundle_SMG_Medium_01", AS+"WeaponAnimationBundle"),
    "bHasFrontendOffsetTransform": True, "FrontendOffsetTransform": {"Translation": {"X": -6.0, "Y": 0.0, "Z": -3.0}, "Scale3D": {"X": 1.2, "Y": 1.2, "Z": 1.2}}},
    [("Fire", "WeaponAutoFiringBehavior", {"ProjectileProperties": ref(P+"DA_ProjectileProperties_LightningGun", AS+"HitScanProjectilePropertiesDataAsset"), "FireRate": RATE,
        "DispersionProfile": ref(P+"DA_DispersionState_LightningGun", AS+"DispersionStateDataAsset")}),
     ("Zoom", "WeaponZoomConfiguration", {"bShowCrosshairWhileZooming": True, "ZoomingTime": .2, "ZoomingBlockingTags": ["Ability.Item.Reload.Pendulum"],
        "ZoomingCurve": {"ExternalCurve": ref("/Game/Discovery/Animation/Curves/DA_ZoomCurve", "/Script/Engine.CurveFloat")}}),
     ("Reload", "WeaponFullReloadBehavior", {"ReloadTimeEmpty": 1.6, "ReloadTimeEmptyRestockTriggerPoint": 1.1, "ReloadTimeTactical": 1.6, "ReloadTimeTacticalRestockTriggerPoint": 1.1}),
     ("Ammo", "ItemAmmoClipOnlyConfiguration", {"MaxAmmo": AMMO})])
who = {"PersistenceDataAsset": keep("DA_Persistence_LightningGun")}; icon = ref(P+"T_LightningGun")
bar = lambda s, v: {"ItemStat": "ItemStat."+s, "ItemStatDisplay": "BarDisplay", "Value": v}
asset("DA_UIMetaData_LightningGun", "/Script/EmbarkUI.UIMetaDataAsset", {"Items": [{"$export": n} for n in ("Info", "Stats", "Skin")]}, [
    ("Info", "InventoryItemMetaData", {**who, "ItemName": {"$text": "LIGHTNING GUN"}, "ItemDescription": {"$text": "A steady beam. Short range, no recoil, no headshots: only your tracking counts."},
        "ItemSubCategory": {"$text": "BEAM"}, "ItemImage": icon, "ItemIcon": icon, "ItemCategory": "RangedWeapon"}),
    ("Stats", "ItemStatsMetaDataItem", {**who, "ItemStats": [bar("Damage", 2.0), bar("FireRate", 10.0), bar("Range", 3.0), bar("Accuracy", 10.0)]}),
    ("Skin", "WeaponSkinMetaDataItem", {"PersistenceDataAsset": keep("DA_Persistence_Skin_LightningGun"), "PrettyName": {"$text": "STANDARD ISSUE"}, "Description": {"$text": "Nothing in your hands but the current."}, "Image": icon})])
save("T_LightningGun", {"kind": "texture", "package": P+"T_LightningGun", "source": "T_LightningGun.png", "srgb": True})
save("S_LightningHum", {"kind": "soundWave", "package": P+"S_LightningHum", "source": "S_LightningHum.wav", "looping": True, "volume": .55,
    "soundClass": "/Game/Discovery/Audio/SoundClasses/Weapons.Weapons", "attenuation": "/Game/Discovery/Audio/Attenuation/Generic_NoOcclusion.Generic_NoOcclusion"})
save("SK_LightningGun", {"kind": "skeletalMesh", "package": P+"SK_LightningGun", "source": "SK_LightningGun.glb", "skeleton": P90+"Base/SK_SMG_Medium_01_A_Skeleton.SK_SMG_Medium_01_A_Skeleton",
    "collision": "none", "scale": 100.0, "materials": [P+"MI_LightningGun.MI_LightningGun"]})
save("SM_LightningGun", {"kind": "staticMesh", "package": P+"SM_LightningGun", "source": "SM_LightningGun.glb", "scale": 100.0, "collision": "none", "materials": [P+"MI_LightningGun.MI_LightningGun"]})
for n in ("Colour", "Surface", "Light"): save("T_LightningGun_"+n, {"kind": "texture", "package": P+"T_LightningGun_"+n, "source": f"T_LightningGun_{n}.dds", "srgb": n != "Surface"})
save("MI_LightningGun", {"kind": "materialInstance", "package": P+"MI_LightningGun", "parent": "/InterchangeAssets/gltf/MaterialInstances/MI_Default_Opaque_DS.MI_Default_Opaque_DS",
    "parentClass": "/Script/Engine.MaterialInstanceConstant", "scalars": {"RoughnessFactor": 1.0, "MetallicFactor": 1.0, "EmissiveStrength": 5.0},
    "vectors": {"BaseColorFactor": [1.0, 1.0, 1.0, 1.0], "EmissiveFactor": [1.0, 1.0, 1.0, 1.0]},
    "textures": {k: f"{P}{n}.{n}" for k, n in (("BaseColorTexture", "T_LightningGun_Colour"), ("MetallicRoughnessTexture", "T_LightningGun_Surface"), ("EmissiveTexture", "T_LightningGun_Light"))}})
save("SM_LightningBeam", {"kind": "staticMesh", "package": P+"SM_LightningBeam", "source": "SM_LightningBeam.glb", "scale": 100.0, "collision": "none", "materials": [ref(P+"M_LightningBeam", "/Script/Engine.Material")]})
save("M_LightningBeam", {"kind": "material", "package": P+"M_LightningBeam", "domain": "surface", "shadingModel": "unlit", "blendMode": "additive", "twoSided": True,
    "shader": "M_LightningBeam.hlsl", "scalars": {"Brightness": 7.0, "Reach": 1000.0, "Slim": 0.0}, "vectors": {"BeamColor": [.22, .62, 1.0, 1.0]}})
