package com.autofix.automobilityfix.mixin;

import io.github.foundationgames.automobility.block.model.SlopeBakedModel;
import io.github.foundationgames.automobility.neoforge.block.render.NeoForgeSlopeBakedModel;
import net.minecraft.client.renderer.texture.TextureAtlasSprite;
import net.neoforged.neoforge.client.model.data.ModelData;
import net.neoforged.neoforge.client.model.data.ModelProperty;
import org.spongepowered.asm.mixin.Final;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.Shadow;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.ModifyVariable;

/**
 * Automobility 0.5.0.h 的 NeoForge 斜坡模型在 getQuads 里直接取
 * ModelData 的 FRAME_SPRITE，没有空值兜底（同方法里 FRAME_COLOR、
 * BORDERED_LEFT/RIGHT 都有 unwrap 兜底，唯独 sprite 漏了）。
 *
 * Xaero 世界地图后台扫描区块时走的是 BakedModel 的三参 getQuads，
 * NeoForge 默认实现会转发成 ModelData.EMPTY，于是 FRAME_SPRITE 取到 null，
 * 一路传到 NeoForgeGeometryBuilder.vertex 的 sprite.getU0() 触发 NPE。
 *
 * 修法：在 getQuads 入口把缺失的 FRAME_SPRITE 补成模型自带的默认边框纹理
 * （SlopeBakedModel#getParticleIcon 就是 getFrameSprite(null, null) -> this.frame），
 * 几何数据保持完整，正常渲染路径的 ModelData 本来就带值，不受影响。
 */
@Mixin(NeoForgeSlopeBakedModel.class)
public abstract class NeoForgeSlopeBakedModelMixin {

    @Shadow
    @Final
    private static ModelProperty<TextureAtlasSprite> FRAME_SPRITE;

    @ModifyVariable(
            method = "getQuads(Lnet/minecraft/world/level/block/state/BlockState;Lnet/minecraft/core/Direction;"
                    + "Lnet/minecraft/util/RandomSource;Lnet/neoforged/neoforge/client/model/data/ModelData;"
                    + "Lnet/minecraft/client/renderer/RenderType;)Ljava/util/List;",
            at = @At("HEAD"), argsOnly = true, index = 4)
    private ModelData automobilityfix$fillMissingFrameSprite(ModelData data) {
        if (data == null || data.get(FRAME_SPRITE) != null) {
            return data;
        }
        TextureAtlasSprite fallback = ((SlopeBakedModel) (Object) this).getParticleIcon();
        if (fallback == null) {
            return data;
        }
        return data.derive().with(FRAME_SPRITE, fallback).build();
    }
}
