package com.autofix.automobilityfix;

import net.neoforged.fml.common.Mod;

/**
 * 本 mod 没有游戏逻辑，唯一作用是让 FancyModLoader 认可这是一个 mod 并加载
 * 同 jar 内声明的 mixin 配置（automobilityxaerofix.mixins.json）。
 */
@Mod(AutomobilityXaeroFix.MOD_ID)
public final class AutomobilityXaeroFix {

    public static final String MOD_ID = "automobilityxaerofix";

    public AutomobilityXaeroFix() {
    }
}
