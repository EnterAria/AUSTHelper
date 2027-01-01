export class AustEndpoints {
  // AUST 教务（EAMS）建议使用 https；登录页也是 https，cookie 也取自 https 域名。
  static readonly WEBVPN_BASE: string = 'https://vpn.aust.edu.cn'
  static readonly DIRECT_BASE: string = 'https://jwgl.aust.edu.cn'
  static readonly BASE: string = AustEndpoints.WEBVPN_BASE
  static readonly EAMS: string = `${AustEndpoints.BASE}/eams`

  // 通用 EAMS action（不同学校字段/返回格式可能不同，解析在 Network.ets 里做兼容）
  static readonly CURRENT_TERM: string = `${AustEndpoints.EAMS}/stdCurrentTerm.action`
  static readonly USER_INFO: string = `${AustEndpoints.EAMS}/stdBasicInfo.action`
  static readonly NOTICES: string = `${AustEndpoints.EAMS}/notice.action`
  static readonly DATA_QUERY: string = `${AustEndpoints.EAMS}/dataQuery.action`

  static readonly EAMS_COURSE_TABLE: string = `${AustEndpoints.EAMS}/courseTableForStd!courseTable.action`

  // 以下功能在不同学校的 EAMS 上差异很大：先保留占位，避免拼到根路径导致 404
  static readonly SCORES: string = `${AustEndpoints.DATA_QUERY}`
  static readonly EXAMS: string = `${AustEndpoints.DATA_QUERY}`
  static readonly EXPERIMENTS: string = `${AustEndpoints.DATA_QUERY}`

  // 原项目的评教接口不是 EAMS 标准接口；AUST 若无该系统，后续再对接
  static readonly EVALUATE_LIST: string = `${AustEndpoints.BASE}/index.php?c=index&a=pagerList`
  static readonly EVALUATE_POST: string = `${AustEndpoints.BASE}/index.php?c=index&a=pagerPost`
}

