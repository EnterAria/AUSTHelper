import { CustomTheme } from '@ohos.arkui.theme'
import { uiMaterial } from '@kit.ArkUI'
import { windowsUtil } from '../util/WindowsUtil'

// HDS 自定义主题:品牌蓝注入系统主题令牌,WithTheme 包裹后
// 系统组件(Button/Toggle/Checkbox/Select/菜单/Progress 等)原生跟随品牌色
export const austTheme: CustomTheme = {
  colors: {
    brand: $r('app.color.main_color'),
    compBackgroundEmphasize: $r('app.color.main_color'),
    fontEmphasize: $r('app.color.main_color'),
    iconEmphasize: $r('app.color.main_color')
  }
}

// 原生列表卡:系统卡片色 + 系统圆角,无自绘描边/阴影/模糊
// (与系统"设置"等应用的列表卡同款,深浅色由系统令牌自适应)
@ObservedV2
export class ListCardModifier implements AttributeModifier<CommonAttribute> {
  applyNormalAttribute(instance: CommonAttribute): void {
    instance.backgroundColor($r('app.color.card_back_color'))
    instance.borderRadius($r('sys.float.ohos_id_corner_radius_default_l'))
  }
}

// 原生浮层材质:系统厚材质模糊(仅用于静态浮层,如 PC 自绘标题栏)
@ObservedV2
export class FloatMaterialModifier implements AttributeModifier<CommonAttribute> {
  applyNormalAttribute(instance: CommonAttribute): void {
    instance.backgroundBlurStyle(BlurStyle.COMPONENT_THICK, { adaptiveColor: AdaptiveColor.DEFAULT })
  }
}

export const listCardMod: ListCardModifier = new ListCardModifier()
export const floatMaterialMod: FloatMaterialModifier = new FloatMaterialModifier()

@ObservedV2
class AgendaModifier implements AttributeModifier<CommonAttribute> {
  applyNormalAttribute(instance: CommonAttribute): void {
    instance.linearGradient({
      angle: 115,
      colors: [[$r('app.color.agenda_surface'), 0], [$r('app.color.agenda_highlight'), 1]]
    }).borderRadius(24).clip(true)
  }
}

export const agendaMod = new AgendaModifier()

// 滚动视口延伸到屏幕底边，手势区留白跟随最后一项滚动。
@ObservedV2
class PageBodyModifier implements AttributeModifier<CommonAttribute> {
  applyNormalAttribute(instance: CommonAttribute): void {
    instance.ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.BOTTOM])
      .height(LayoutPolicy.matchParent)
  }
}

export const pageBodyMod = new PageBodyModifier()

export function pageEndOffset(spacing: number = 16): number {
  return windowsUtil.bottomInset + spacing
}

// 官方沉浸光感材质(API 26 uiMaterial):用于底部悬浮页签和操作按钮,
// 样式交由系统默认策略,设备算力不足时自动降级为纯色/阴影
export function floatingMaterial(): uiMaterial.ImmersiveMaterial {
  return new uiMaterial.ImmersiveMaterial({})
}

// 可操作控件启用系统形变与按压光效，选中态使用学校蓝透色。
export function controlMaterial(selected: boolean = false): uiMaterial.ImmersiveMaterial {
  return new uiMaterial.ImmersiveMaterial({
    interactive: true,
    lightEffect: { color: $r('app.color.control_light') },
    materialColor: selected ? $r('app.color.selected_material_tint') : Color.Transparent
  })
}

// 内容入场:淡入 + 上滑(原生摩擦曲线)
export function riseIn(): TransitionEffect {
  return TransitionEffect.OPACITY
    .combine(TransitionEffect.translate({ y: 16 }))
    .animation({ duration: 280, curve: Curve.Friction })
}
