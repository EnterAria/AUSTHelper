import { fileIo } from '@kit.CoreFileKit'
import { image } from '@kit.ImageKit'
import { photoAccessHelper } from '@kit.MediaLibraryKit'
import { userData } from 'core'
import { globalContext } from '../entryability/EntryAbility'
import { showToast } from './ToolsUtil'

function avatarPath(): string {
  const owner = userData.mobileSession.userCode
  return userData.mobileLoggedIn && owner ? globalContext.filesDir + '/avatar-' + encodeURIComponent(owner) + '.png' : ''
}

async function orientPhoto(photo: image.PixelMap, orientation: image.Orientation): Promise<void> {
  if (orientation === image.Orientation.TOP_RIGHT || orientation === image.Orientation.LEFT_TOP ||
    orientation === image.Orientation.RIGHT_BOTTOM) {
    await photo.flip(true, false)
  } else if (orientation === image.Orientation.BOTTOM_LEFT) {
    await photo.flip(false, true)
  }
  if (orientation === image.Orientation.RIGHT_TOP || orientation === image.Orientation.RIGHT_BOTTOM) {
    await photo.rotate(90)
  } else if (orientation === image.Orientation.BOTTOM_RIGHT) {
    await photo.rotate(180)
  } else if (orientation === image.Orientation.LEFT_BOTTOM || orientation === image.Orientation.LEFT_TOP) {
    await photo.rotate(270)
  }
}

async function thumbnail(uri: string): Promise<image.PixelMap> {
  const file = await fileIo.open(uri, fileIo.OpenMode.READ_ONLY)
  let source: image.ImageSource | undefined = undefined
  try {
    source = image.createImageSource(file.fd)
    const info = await source.getImageInfo()
    const side = Math.min(info.size.width, info.size.height)
    const target = Math.min(side, 320)
    const photo = await source.createPixelMap({
      editable: true,
      desiredRegion: {
        x: Math.floor((info.size.width - side) / 2),
        y: Math.floor((info.size.height - side) / 2),
        size: { width: side, height: side }
      },
      desiredSize: { width: target, height: target },
      cropAndScaleStrategy: image.CropAndScaleStrategy.CROP_FIRST
    })
    const metadata = await source.readImageMetadata([image.PropertyKey.ORIENTATION]).catch(() => undefined)
    await orientPhoto(photo, metadata?.exifMetadata?.orientation ?? image.Orientation.TOP_LEFT)
    return photo
  } finally {
    await Promise.all([source?.release(), fileIo.close(file)])
  }
}

async function saveAvatar(path: string, photo: image.PixelMap): Promise<void> {
  // 完整写入同目录临时文件，再原子替换，避免中断时丢失原头像。
  const temp = path + '.tmp'
  const packer = image.createImagePacker()
  try {
    const file = await fileIo.open(temp, fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC)
    try {
      await packer.packToFile(photo, file.fd, { format: 'image/png', quality: 100 })
    } finally {
      await fileIo.close(file)
    }
    await fileIo.rename(temp, path)
  } catch (error) {
    await fileIo.unlink(temp).catch(() => {})
    throw error as Error
  } finally {
    await packer.release()
  }
}

@ObservedV2
export class AvatarState {
  @Trace photo: image.PixelMap | undefined = undefined
  @Trace busy: boolean = false
  private path: string = ''
  private revision: number = 0

  async syncAccount(): Promise<void> {
    const path = avatarPath()
    if (this.path === path) {
      return
    }
    this.path = path
    this.photo = undefined
    const revision = ++this.revision
    if (path && await fileIo.access(path).catch(() => false)) {
      const stored = await thumbnail(path).catch(() => undefined)
      if (revision === this.revision) {
        this.photo = stored
      }
    }
  }

  async update(reset: boolean): Promise<void> {
    const path = avatarPath()
    if (!path || path !== this.path || this.busy) {
      return
    }
    this.busy = true
    try {
      let next: image.PixelMap | undefined = undefined
      if (reset) {
        await fileIo.unlink(path)
      } else {
        const options = new photoAccessHelper.PhotoSelectOptions()
        options.MIMEType = photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE
        options.maxSelectNumber = 1
        options.isEditSupported = true
        options.isPreviewForSingleSelectionSupported = true
        const selection = await new photoAccessHelper.PhotoViewPicker().select(options)
        if (!selection.photoUris.length || avatarPath() !== path) {
          return
        }
        next = await thumbnail(selection.photoUris[0])
        await saveAvatar(path, next)
      }
      if (this.path === path) {
        this.revision++
        this.photo = next
      }
    } catch {
      showToast($r('app.string.avatar_failed'))
    } finally {
      this.busy = false
    }
  }
}

export const avatarState = new AvatarState()
