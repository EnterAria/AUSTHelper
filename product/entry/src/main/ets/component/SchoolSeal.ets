@Builder
export function SchoolSeal(large: boolean = false) {
  Image($r('app.media.app_icon'))
    .size({ width: large ? 204 : 164, height: large ? 204 : 164 })
    .objectFit(ImageFit.Contain)
    .colorFilter(new ColorFilter([
      0, 0, 0, 0, 255,
      0, 0, 0, 0, 255,
      0, 0, 0, 0, 255,
      0, 0, 0, 1, 0
    ]))
    .opacity(large ? 0.135 : 0.12)
    .position(large ? { right: -42, bottom: -44 } : undefined)
    .translate({ x: large ? 0 : 31, y: large ? 0 : 26 })
    .draggable(false)
    .accessibilityLevel('no')
}
