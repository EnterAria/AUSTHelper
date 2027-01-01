export interface ScoreSummary {
  credits: number
  weightedGpa: number
}

/** 学分、绩点交替排列，缺失的绩点用 NaN 表示。 */
export const summarizeScores: (pairs: Float64Array) => ScoreSummary
/** 每行一个教室。原地把占用字符编码替换为连续空闲的结束节次。 */
export const computeRoomWindows: (cells: Uint16Array, periods: number) => void
