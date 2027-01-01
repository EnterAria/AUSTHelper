import { summarizeScores } from 'libauststudy.so'
import { ScoreGroup, ScoreItem } from 'core'

export class ScoreResults {
  groups: ScoreGroup[] = []
  count: number = 0
  credits: number = 0
  weightedGpa: string = '--'
}

export function filterScores(groups: ScoreGroup[], term: string | undefined, query: string): ScoreResults {
  const result = new ScoreResults()
  const keyword = query.trim().toLowerCase()
  const pairs: number[] = []
  for (const group of groups) {
    if (term !== undefined && group.term !== term) {
      continue
    }
    const list = keyword ? group.list.filter((item: ScoreItem) => item.subject.toLowerCase().includes(keyword)) : group.list
    if (list.length === 0) {
      continue
    }
    result.groups.push({ term: group.term, list: list })
    result.count += list.length
    for (const item of list) {
      const points = (item.gradePoint ?? '').toString().trim()
      pairs.push(item.credit, points ? Number(points) : Number.NaN)
    }
  }
  const summary = summarizeScores(new Float64Array(pairs))
  result.credits = Number(summary.credits.toFixed(2))
  if (Number.isFinite(summary.weightedGpa)) {
    result.weightedGpa = summary.weightedGpa.toFixed(2)
  }
  return result
}

export function isFailedScore(item: ScoreItem): boolean {
  const score = (item.score ?? '').toString().trim()
  return item.notes === '未通过' || /^(不及格|不合格|未通过|缺考)$/.test(score) ||
    (score.length > 0 && Number.isFinite(Number(score)) && Number(score) < 60)
}
