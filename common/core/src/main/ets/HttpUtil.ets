import { http } from '@kit.NetworkKit'

class HttpUtil {
  private async doRequest(url: string, option: http.HttpRequestOptions): Promise<http.HttpResponse> {
    option.connectTimeout = option.connectTimeout ?? 10000
    option.readTimeout = option.readTimeout ?? 15000
    const request = http.createHttp()
    try {
      return await request.request(url, option)
    } finally {
      request.destroy()
    }
  }

  get(url: string, option: http.HttpRequestOptions = {}): Promise<http.HttpResponse> {
    option.method = http.RequestMethod.GET
    return this.doRequest(url, option)
  }

  post(url: string, option: http.HttpRequestOptions = {}): Promise<http.HttpResponse> {
    option.method = http.RequestMethod.POST
    return this.doRequest(url, option)
  }
}

export const httpUtil = new HttpUtil()