import { fileIo as fs } from '@kit.CoreFileKit'
import { cryptoFramework } from '@kit.CryptoArchitectureKit'
import { http } from '@kit.NetworkKit'
import { util } from '@kit.ArkTS'
import { ScAttachment } from './SecondClassTypes'

const MAX_BYTES = 5 * 1024 * 1024
const BUCKET = 'gytx-2ketang'
const REGION = 'cn-hangzhou'

export class ScUpload {
  name: string = ''
  body: ArrayBuffer = new ArrayBuffer(0)
  path: string = ''
  contentType: string = 'application/octet-stream'
  type: number = 6

  static async read(uri: string): Promise<ScUpload> {
    const file = await fs.open(uri, fs.OpenMode.READ_ONLY)
    try {
      const result = new ScUpload()
      result.name = file.name
      const dot = result.name.lastIndexOf('.')
      const suffix = dot < 0 ? '' : result.name.substring(dot + 1).toLowerCase()
      const size = (await fs.stat(file.fd)).size
      if (size <= 0 || size > MAX_BYTES || !/^[a-z0-9]{0,12}$/.test(suffix) ||
        ['php', 'html', 'py', 'js', 'ts', 'apk'].includes(suffix)) {
        throw new Error('Invalid file')
      }
      result.body = new ArrayBuffer(size)
      if (await fs.read(file.fd, result.body) !== size) {
        throw new Error('Incomplete file')
      }
      result.path = 'activity/' + Date.now() + '/' + util.generateRandomUUID() + (suffix ? '.' + suffix : '')
      if (['png', 'gif', 'jpg', 'jpeg', 'heic', 'webp'].includes(suffix)) {
        result.type = 1
        result.contentType = 'image/' + (suffix === 'jpg' ? 'jpeg' : suffix)
      } else if (suffix === 'doc' || suffix === 'docx') {
        result.type = 3
      } else if (suffix === 'xls' || suffix === 'xlsx') {
        result.type = 4
      } else if (suffix === 'pdf') {
        result.type = 5
        result.contentType = 'application/pdf'
      }
      return result
    } finally {
      await fs.close(file)
    }
  }
}

function hex(bytes: Uint8Array): string {
  let result = ''
  for (const value of bytes) {
    result += value.toString(16).padStart(2, '0')
  }
  return result
}

async function uploadHeaders(file: ScUpload, time: string, access: string, secret: string,
  ticket: string): Promise<Record<string, string>> {
  const encoder = new util.TextEncoder()
  const day = time.substring(0, 8)
  const scope = day + '/' + REGION + '/oss/aliyun_v4_request'
  const headers: Record<string, string> = {}
  headers['content-type'] = file.contentType
  headers['x-oss-content-sha256'] = 'UNSIGNED-PAYLOAD'
  headers['x-oss-date'] = time
  headers['x-oss-security-token'] = ticket
  let canonical = 'PUT\n/' + BUCKET + '/' + file.path + '\n\n'
  for (const name of Object.keys(headers).sort()) {
    canonical += name + ':' + headers[name] + '\n'
  }
  canonical += '\n\nUNSIGNED-PAYLOAD'
  const digest = cryptoFramework.createMd('SHA256')
  await digest.update({ data: encoder.encodeInto(canonical) })
  const message = 'OSS4-HMAC-SHA256\n' + time + '\n' + scope + '\n' + hex((await digest.digest()).data)
  const generator = cryptoFramework.createSymKeyGenerator('HMAC')
  let key = encoder.encodeInto('aliyun_v4' + secret)
  for (const value of [day, REGION, 'oss', 'aliyun_v4_request', message]) {
    const mac = cryptoFramework.createMac('SHA256')
    const symKey = await generator.convertKey({ data: key })
    await mac.init(symKey)
    await mac.update({ data: encoder.encodeInto(value) })
    key = (await mac.doFinal()).data
  }
  headers['Authorization'] = 'OSS4-HMAC-SHA256 Credential=' + access + '/' + scope + ',Signature=' + hex(key)
  return headers
}

// 选择文件时只读本地内容，用户确认提交后才用本次请求的临时凭证直传。
export async function uploadScFiles(files: ScUpload[], access: string, secret: string,
  ticket: string): Promise<ScAttachment[]> {
  if (!access || !secret || !ticket) {
    throw new Error('Upload unavailable')
  }
  const result: ScAttachment[] = []
  for (const file of files) {
    const url = 'https://' + BUCKET + '.oss-' + REGION + '.aliyuncs.com/' + file.path
    const time = new Date().toISOString().replace(/[-:]/g, '').replace(/\.\d{3}Z$/, 'Z')
    const headers = await uploadHeaders(file, time, access, secret, ticket)
    const client = http.createHttp()
    try {
      const response = await client.request(url, {
        method: http.RequestMethod.PUT, header: headers, extraData: file.body,
        connectTimeout: 15000, readTimeout: 45000, maxRedirects: 0, usingCache: false
      })
      if (response.responseCode !== 200) {
        throw new Error('Upload failed')
      }
      const saved = new ScAttachment()
      saved.name = file.name
      saved.type = file.type
      saved.size = file.body.byteLength
      saved.url = url
      result.push(saved)
    } finally {
      client.destroy()
    }
  }
  return result
}
