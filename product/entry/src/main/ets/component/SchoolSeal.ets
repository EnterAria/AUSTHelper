@Builder
export function SchoolSeal() {
  Image($r('app.media.app_icon'))
    .size({ width: 164, height: 164 })
    .objectFit(ImageFit.Contain)
    .colorFilter(new ColorFilter([
      0, 0, 0, 0, 255,
      0, 0, 0, 0, 255,
      0, 0, 0, 0, 255,
      0, 0, 0, 1, 0
    ]))
    .opacity(0.12)
    .translate({ x: 31, y: 26 })
    .draggable(false)
    .accessibilityLevel('no')
}
