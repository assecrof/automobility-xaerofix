# Automobility × Xaero Fix

A tiny client-side hotfix for the crash that happens when **Xaero's World Map** scans
a chunk containing an **Automobility** slope block.

```
java.lang.NullPointerException: Cannot invoke "TextureAtlasSprite.getU0()" because "sprite" is null
  at automobility/...NeoForgeGeometryBuilder.vertex(NeoForgeGeometryBuilder.java:56)
  at automobility/...SlopeBakedModel.rightTriPrism(SlopeBakedModel.java:143)
  at automobility/...SlopeBakedModel.buildSlopeGeometry(SlopeBakedModel.java:83)
  at automobility/...NeoForgeSlopeBakedModel.getQuads(NeoForgeSlopeBakedModel.java:83)
  at xaerolib/...NeoForgeBlockModelUtils.getQuads(NeoForgeBlockModelUtils.java:39)
  at xaerolib/...BlockTranslucencyUtils.getModelBasedTranslucency(BlockTranslucencyUtils.java:42)
  at xaeroworldmap/...MapWriter.shouldOverlay(MapWriter.java:650)
```

> **Status:** verified in-game on 2026-12-04 against the setup listed under
> [Compatibility](#compatibility) — the mixin applies and the world map scans slope-block
> chunks without crashing.

## Root cause

`NeoForgeSlopeBakedModel#getQuads` reads the frame sprite out of `ModelData`:

```java
TextureAtlasSprite sprite = modelData.get(FRAME_SPRITE);   // null for ModelData.EMPTY
```

`FRAME_SPRITE` is only ever populated by `getModelData(level, pos, state, data)`. XaeroLib
does not have a level/position, so it calls the model directly:

```java
baked.getQuads(state, dir, threadRandom, ModelData.EMPTY, null);   // NeoForgeBlockModelUtils:39
```

`ModelData.EMPTY` has no `FRAME_SPRITE`, so `sprite` is `null` and it is passed all the way
down to `NeoForgeGeometryBuilder.vertex`, which calls `sprite.getU0()` → NPE.

Notably, the same method *does* null-guard everything else:

| property | fallback when absent |
|---|---|
| `FRAME_COLOR` | `unwrap(Integer)` → `-1` |
| `BORDERED_LEFT` / `BORDERED_RIGHT` | `unwrap(Boolean)` → `false` |
| `FRAME_SPRITE` | **none** ← the bug |

## How this patch fixes it

One Mixin, injected at the head of `getQuads`: if `FRAME_SPRITE` is missing, fill it with
the model's own default frame sprite before the geometry is built.

```java
@ModifyVariable(method = "getQuads(...)Ljava/util/List;", at = @At("HEAD"), argsOnly = true, index = 4)
private ModelData automobilityfix$fillMissingFrameSprite(ModelData data) {
    if (data == null || data.get(FRAME_SPRITE) != null) return data;
    TextureAtlasSprite fallback = ((SlopeBakedModel) (Object) this).getParticleIcon();
    return fallback == null ? data : data.derive().with(FRAME_SPRITE, fallback).build();
}
```

`getParticleIcon()` is `getFrameSprite(null, null)`, which returns `this.frame` — the same
sprite the normal render path uses when no neighbour overrides it. So the geometry that
Xaero receives is exactly what it would have seen with a real `ModelData`.

It is deliberately **not** injected into `NeoForgeGeometryBuilder#vertex`: cancelling there
would break the builder's four-vertex counting and drop quads.

Alternative considered (and why not): returning `Collections.emptyList()` when the sprite is
missing would also stop the crash, but it makes slopes disappear for *every* caller that
passes an empty `ModelData`. Filling the sprite keeps the block visible.

## Compatibility

| | |
|---|---|
| Minecraft | 1.21.1 |
| Loader | NeoForge 21.1.x (built against 21.1.265) |
| Automobility | 0.5.0.h (the only 1.21.1 NeoForge release) |
| Xaero's World Map | 1.47.0 + XaeroLib 1.7.3 (likely any 1.43+) |
| Side | **client only** — no server change, no networking |

## Install

1. Drop `automobility-xaerofix-1.0.0.jar` into `mods/`.
2. Turn **Chunk Updates** back on in Xaero's World Map settings.
3. Verify in `logs/latest.log`:

```
Mixing NeoForgeSlopeBakedModelMixin from automobilityxaerofix.mixins.json into io.github.foundationgames.automobility.neoforge.block.render.NeoForgeSlopeBakedModel
```

Uninstall = delete the jar. Nothing is patched on disk.

## Build from source

No Gradle. The mod is compiled directly against the jars the launcher already has.

```bash
MC_DIR=/path/to/.minecraft ./build.sh
```

`build.sh` reads `MC_DIR` (libraries + default mods dir), `MODS_DIR` (only needed when the
launcher uses version isolation, e.g. `versions/<name>/mods`), `NF_VER` (default
`21.1.265`) and `FML_VER` (default `4.0.45`), compiles with `--release 21 -proc:none`,
verifies the injection selector against the installed Automobility jar via `javap`, and
writes `dist/automobility-xaerofix-<version>.jar`.

> `-proc:none` is required: the Mixin annotation processor needs ASM on the processor
> classpath, and a refmap is unnecessary because NeoForge runs with Mojang official names.

## Upstream status

This is not fixed upstream, and it is not a new regression — it is at least three years old:

- **Automobility #67** (2023-09, 1.20.1) — same null-sprite NPE when breaking slopes; a
  community member posted the `if (sprite != null)` fix, never merged.
- **Automobility #154** (2026-07) — title is literally "getQuads NPEs on null frame sprite
  when called with empty ModelData". No reply.
- **Automobility #156** (2026-09) — still open, no maintainer response.
- The repo's default branch has had **no commits since 2025-04-24**.
- **Xaero's side** (CurseForge world map #1278, 2026-07): the author replied that it is
  caused by Automobility, and no guard was added in 1.43–1.47.

So a client-side patch is the only route today.

## License

MIT — see [LICENSE](LICENSE). This mod contains no Automobility code; it only injects into
the class at runtime. Not affiliated with FoundationGames or Xaero.

---

## 中文说明

Xaero 世界地图后台扫描区块时，会用 `ModelData.EMPTY` 直接调 Automobility 斜坡模型的
`getQuads`。`FRAME_SPRITE` 只由 `getModelData` 填充，因此取到 `null`，一路传到
`NeoForgeGeometryBuilder.vertex` 的 `sprite.getU0()` 触发空指针。

同一方法里 `FRAME_COLOR`、`BORDERED_LEFT/RIGHT` 都有 `unwrap` 兜底，唯独 sprite 漏了。
本补丁在 `getQuads` 入口把缺失的 sprite 补成模型自带的默认边框纹理（`getParticleIcon()`
即 `this.frame`），几何完整、正常渲染路径零影响。

纯客户端，服务端不用动；卸载即删 jar。上游三个 issue（#67 / #154 / #156）都没人修，
仓库自 2025-04-24 起零提交，所以才有这个补丁。
