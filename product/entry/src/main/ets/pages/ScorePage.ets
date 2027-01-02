import { ScoreItem, ScoreGroup, network, userData } from 'core'
import { LengthUnit, SymbolGlyphModifier } from "@kit.ArkUI"
import { globalContext } from "../entryability/EntryAbility"
import {
  controlMaterial, floatingMaterial, listCardMod, pageBodyMod, pageEndOffset, secondaryGlass
} from '../component/LightStyles'
import { PageDestination, pageStartOffset } from '../component/PageDestination'
import { SettingsClickItem } from './SettingsPage'
import { image } from '@kit.ImageKit'
import { fileIo, fileUri } from '@kit.CoreFileKit'
import { showToast } from '../util/ToolsUtil'
import { filterScores, isFailedScore, ScoreResults } from '../util/ScoreResults'
import { systemShare } from '@kit.ShareKit'
import { uniformTypeDescriptor } from '@kit.ArkData'

const SCORE_HEADER_HEIGHT = 56
const SHEET_EDGE_BLUR: LinearGradientBlurOptions = {
  direction: GradientDirection.Bottom,
  fractionStops: [[1, 0], [0, 0.035], [0, 0.965], [1, 1]]
}

@Builder
export function scorePageBuilder() {
  ScorePage()
}

function termLabel(code: string): ResourceStr {
  const parts = /^(\d{4})(\d{4})0([1-3])$/.exec(code)
  if (!parts || Number(parts[2]) !== Number(parts[1]) + 1) {
    return code || '--'
  }
  return $r('app.string.score_term_label', parts[1], parts[2].slice(-2), parts[3])
}

@ComponentV2
struct ScoreMetric {
  @Param @Require label: Resource
  @Param @Require value: string

  build() {
    Column({ space: 4 }) {
      Text(this.value)
        .fontSize(22).fontWeight(FontWeight.Bold).fontColor($r('app.color.main_color'))
        .maxLines(1).minFontSize(15).maxFontSize(22)
      Text(this.label).fontSize(13).opacity(0.75).textAlign(TextAlign.Center)
    }.layoutWeight(1)
  }
}

@ComponentV2
struct ScorePage {
  @Local isLoading: boolean = false
  @Local isFail: boolean = false
  @Local showShare: boolean = false
  @Local termOptions: SelectOption[] = [{ value: $r('app.string.score_all_terms') }]
  @Local currentTermIndex: number = 0
  @Local query: string = ''
  @Local results: ScoreResults = new ScoreResults()
  @Local scoreList: ScoreGroup[] = []
  private listScroller: Scroller = new Scroller()
  private scoreRevision: number = 0

  aboutToAppear(): void {
    this.loadScores()
  }

  private async loadScores(): Promise<void> {
    if (this.isLoading) {
      return
    }
    this.isLoading = true
    this.isFail = false
    try {
      const owner = userData.mobileSession.userCode
      const scores = await network.getScores()
      if (owner && owner !== userData.mobileSession.userCode) {
        this.scoreList = []
        this.results = new ScoreResults()
        this.isFail = true
        return
      }
      if (!scores) {
        this.isFail = true
        return
      }
      const selectedTerm = this.scoreList[this.currentTermIndex - 1]?.term
      this.scoreRevision++
      this.scoreList = scores.slice().sort((left: ScoreGroup, right: ScoreGroup) => right.term.localeCompare(left.term))
      const options: SelectOption[] = [{ value: $r('app.string.score_all_terms') }]
      for (const group of this.scoreList) {
        options.push({ value: termLabel(group.term) })
      }
      this.termOptions = options
      this.currentTermIndex = this.scoreList.findIndex((group: ScoreGroup) => group.term === selectedTerm) + 1
      this.applyFilter()
    } catch {
      this.isFail = true
    } finally {
      this.isLoading = false
    }
  }

  private applyFilter(resetScroll: boolean = false): void {
    if (resetScroll && this.results.count > 0) {
      this.listScroller.scrollToIndex(0)
    }
    const term = this.scoreList[this.currentTermIndex - 1]?.term
    this.results = filterScores(this.scoreList, term, this.query)
  }

  @Builder
  scoreCard(score: ScoreItem) {
    Row({ space: 12 }) {
      Column({ space: 6 }) {
        Text(score.subject).fontWeight(FontWeight.Medium).fontSize(18)
        if (score.lessonType || score.subjectType || score.examType || score.notes) {
          Text([score.lessonType, score.subjectType, score.examType, score.notes].filter((tag: string) => !!tag).join(' · '))
            .fontSize(13)
            .fontColor(isFailedScore(score) ? $r('sys.color.warning') : $r('app.color.text_color'))
        }
        Flex({ wrap: FlexWrap.Wrap }) {
          if (score.credit > 0) {
            Text() {
              Span(`${score.credit} `)
              Span($r('app.string.credit'))
            }.fontSize(13).margin({ right: 12 })
          }
          if (score.gradePoint?.toString().trim()) {
            Text() {
              Span($r('app.string.gpa'))
              Span(` ${score.gradePoint}`)
            }.fontSize(13).margin({ right: 12 })
          }
          if (score.ranking[0] && score.ranking[1]) {
            Text() {
              Span($r('app.string.ranking'))
              Span(` ${score.ranking[0]}/${score.ranking[1]}`)
            }.fontSize(13)
          }
        }.opacity(0.75)
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      Text(score.score || '--')
        .fontSize(30)
        .fontWeight(FontWeight.Bold)
        .fontColor(isFailedScore(score) ? $r('sys.color.warning') : $r('app.color.text_color'))
        .constraintSize({ maxWidth: '40%' })
        .textAlign(TextAlign.End)
    }.padding(16).width('100%')
  }

  @Builder
  private filters() {
    Row({ space: 8 }) {
      Search({ value: this.query, placeholder: $r('app.string.score_search') })
        .layoutWeight(1)
        .height(42)
        .systemMaterial(controlMaterial())
        .onChange((value: string) => {
          this.query = value
          this.applyFilter(true)
        })
      Select(this.termOptions)
        .enabled(this.termOptions.length > 1)
        .font({ size: 14, weight: FontWeight.Medium })
        .selected(this.currentTermIndex)
        .value(this.termOptions[this.currentTermIndex].value)
        .constraintSize({ maxWidth: '54%' })
        .systemMaterial(controlMaterial())
        .menuSystemMaterial(floatingMaterial())
        .onSelect((index: number) => {
          this.currentTermIndex = index
          this.applyFilter(true)
        })
    }.width('100%')
    .height(SCORE_HEADER_HEIGHT)
    .padding({ left: 16, right: 16 })
  }

  build() {
    PageDestination({
      title: $r('app.string.transcript'),
      header: { builder: (): void => this.filters(), height: SCORE_HEADER_HEIGHT },
      menus: [
        {
          value: $r('app.string.refresh'),
          symbolIcon: new SymbolGlyphModifier($r('sys.symbol.arrow_clockwise')),
          action: () => {
            this.loadScores()
          },
          isEnabled: !this.isLoading
        },
        {
          value: $r('app.string.share'),
          symbolIcon: new SymbolGlyphModifier($r('sys.symbol.share')),
          action: () => {
            this.showShare = true
          },
          isEnabled: !this.isLoading && this.results.count > 0
        }
      ]
    }) {
      Column({ space: 12 }) {
        if (this.isLoading && this.scoreList.length === 0) {
          LoadingProgress().size({ width: 48, height: 48 })
        } else if (this.isFail && this.scoreList.length === 0) {
          Text($r('app.string.acquisition_failed')).fontSize(18)
          Button($r('app.string.retry'))
            .attributeModifier(secondaryGlass)
            .onClick(() => this.loadScores())
        } else if (this.scoreList.length === 0) {
          Text($r('app.string.score_empty')).fontSize(18).opacity(0.75)
        } else {
          if (this.isLoading) {
            LoadingProgress().size({ width: 24, height: 24 })
          } else if (this.isFail) {
            Row({ space: 10 }) {
              Text($r('app.string.acquisition_failed')).fontSize(14)
              Button($r('app.string.retry')).fontSize(14)
                .attributeModifier(secondaryGlass)
                .onClick(() => this.loadScores())
            }
          }
          if (this.results.count > 0) {
            List({ space: 10, scroller: this.listScroller }) {
              ListItem() {
                Row() {
                  ScoreMetric({ label: $r('app.string.score_count'), value: this.results.count.toString() })
                  ScoreMetric({ label: $r('app.string.score_credits'), value: this.results.credits.toString() })
                  ScoreMetric({ label: $r('app.string.score_weighted_gpa'), value: this.results.weightedGpa })
                }.width('100%').padding({ top: 16, bottom: 16 })
              }.attributeModifier(listCardMod)
              ForEach(this.results.groups, (group: ScoreGroup) => {
                ListItem() {
                  Text(termLabel(group.term))
                    .fontSize(15)
                    .fontWeight(FontWeight.Medium)
                    .opacity(0.75)
                    .padding({ top: 6, left: 5 })
                }
                ForEach(group.list, (score: ScoreItem) => {
                  ListItem() {
                    this.scoreCard(score)
                  }.attributeModifier(listCardMod)
                }, (item: ScoreItem, index: number) => `${item.id}:${index}`)
              }, (group: ScoreGroup, index: number) => `${this.scoreRevision}:${index}:${group.term}:${this.query}`)
            }.layoutWeight(1).width('100%').scrollBar(BarState.Auto)
            .contentEndOffset(pageEndOffset())
            .contentStartOffset(this.isLoading || this.isFail ? 0 : pageStartOffset() + SCORE_HEADER_HEIGHT)
          } else {
            Text(this.query.trim() ? $r('app.string.score_no_results') : $r('app.string.score_empty'))
              .fontSize(17).opacity(0.75).layoutWeight(1).textAlign(TextAlign.Center)
          }
        }
      }
      .width('100%')
      .attributeModifier(pageBodyMod)
      .padding({
        top: this.results.count === 0 || this.isLoading || this.isFail ? pageStartOffset() + SCORE_HEADER_HEIGHT : 0,
        left: 16, right: 16
      })
      .justifyContent(FlexAlign.Center)
      .bindSheet(this.showShare!!, this.share(), {
        title: { title: $r('app.string.share') },
        detents: [SheetSize.LARGE],
        onDisappear: () => {
          this.showShare = false
        }
      })
    }
  }

  @Builder
  share() {
    ShareSourcePage({ scoreList: this.results.groups })
  }
}

@ComponentV2
struct ShareSourcePage{
  @Param scoreList: ScoreGroup[] = []
  @Local selectedScores: ScoreItem[] = []
  @Local isSelect: boolean = true
  @Local isSharing: boolean = false

  private async shareScores(): Promise<void> {
    if (this.isSharing) {
      return
    }
    if (canIUse('SystemCapability.Collaboration.SystemShare')) {
      this.isSharing = true
      try {
        const path = `${globalContext.cacheDir}/score-${Date.now()}.jpg`
        const snapshot = this.getUIContext().getComponentSnapshot()
        const pixelMap = await snapshot.get('ShareScore', { scale: 1, waitUntilRenderFinished: true })
        let packer: image.ImagePacker | undefined = undefined
        try {
          packer = image.createImagePacker()
          const file = await fileIo.open(path, fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE)
          try {
            await packer.packToFile(pixelMap, file.fd, { format: 'image/jpeg', quality: 95 })
          } finally {
            await fileIo.close(file)
          }
        } finally {
          await Promise.all([pixelMap.release(), packer?.release()])
        }
        const data = new systemShare.SharedData({
          utd: uniformTypeDescriptor.UniformDataType.IMAGE,
          uri: fileUri.getUriFromPath(path)
        })
        const controller = new systemShare.ShareController(data)
        await controller.show(globalContext, {
          previewMode: systemShare.SharePreviewMode.DETAIL,
          selectionMode: systemShare.SelectionMode.SINGLE
        })
      } catch {
        showToast($r('app.string.score_share_failed'))
      } finally {
        this.isSharing = false
      }
    } else {
      showToast($r('app.string.score_share_failed'))
    }
  }

  build() {
    if(this.isSelect){
      Column({space: 10}){
        List({space: 10}){
          ForEach(this.scoreList, (scoreGroup: ScoreGroup) => {
            ListItem() {
              Text(termLabel(scoreGroup.term))
                .fontSize(16)
                .fontWeight(FontWeight.Medium)
                .textAlign(TextAlign.Start)
                .width('100%')
                .opacity(0.9)
                .padding({ top: 5, left: 5, right: 5 })
            }

            ForEach(scoreGroup.list, (score: ScoreItem) => {
              ListItem() {
                Flex({ justifyContent: FlexAlign.SpaceBetween, alignItems: ItemAlign.Center, space: {main: {value: 10, unit: LengthUnit.VP}} }) {
                  Button({type: ButtonType.Normal, stateEffect: true}){
                    Row(){
                      Text(score.subject).fontSize(20).fontWeight(FontWeight.Medium).maxLines(1).width('80%').textAlign(TextAlign.Start).textOverflow({overflow: TextOverflow.Ellipsis})
                      Text(score.score).fontSize(20).fontWeight(FontWeight.Bold).fontColor(isFailedScore(score) ? $r('sys.color.warning') : $r('app.color.text_color'))
                    }.width('100%').justifyContent(FlexAlign.SpaceBetween)
                  }
                  .attributeModifier(listCardMod)
                  .height(45)
                  .padding({left: 15, right: 15})
                  .onClick(()=>{
                    if(this.selectedScores.includes(score)){
                      this.selectedScores = this.selectedScores.filter(item => item !== score)
                    }else{
                      this.selectedScores.push(score)
                    }
                  })
                  Checkbox()
                    .width(30)
                    .height(30)
                    .selectedColor($r('app.color.main_color'))
                    .select(this.selectedScores.includes(score))
                    .onChange((checked)=>{
                      this.selectedScores = this.selectedScores.filter(item => item !== score)
                      if(checked){
                        this.selectedScores.push(score)
                      }
                    })
                }
              }
            }, (item: ScoreItem, index: number) => `${item.id}:${index}`)
          }, (group: ScoreGroup, index: number) => `${group.term}:${index}`)
        }.chainAnimation(true)
        .layoutWeight(1)
        .contentStartOffset(18)
        .contentEndOffset(18)
        .linearGradientBlur(12, SHEET_EDGE_BLUR)
        .scrollBar(BarState.Off)

        SettingsClickItem({
          symbol: $r('sys.symbol.checkmark'),
          message: $r('app.string.sure'),
          isEnabled: this.selectedScores.length > 0,
          onPress: ()=>{
            this.isSelect = false
          }
        })
      }.padding({bottom: 16})
      .margin({ left: 16, right: 16, top: 5 })
      .transition(TransitionEffect.OPACITY.animation({duration: 150}))
    }else{
      Scroll(){
        Column({space: 10}){
          // 分享海报固定浅色(渲染为图片外发,不随系统深色模式),故此处颜色均为写死值
          Stack(){
            Stack({alignContent: Alignment.BottomEnd}){
              Column({space: 18}){
                Text($r('app.string.transcript')).fontSize(26).fontWeight(FontWeight.Bold).fontColor(Color.Black).opacity(0.8)

                Column(){
                  ForEach(this.selectedScores, (score: ScoreItem, index: number)=>{
                    Flex({justifyContent: FlexAlign.SpaceBetween, alignItems: ItemAlign.Start, space: {main: {value: 10, unit:LengthUnit.VP}}}){
                      Column({space: 2}){
                        Text(score.subject).fontSize(20).fontWeight(FontWeight.Medium).maxLines(2).textOverflow({overflow: TextOverflow.Ellipsis}).fontColor(Color.Black)
                        Row({space: 5}){
                          Text(score.examType)
                            .padding({
                              left: 5,
                              right: 5,
                              top: 3,
                              bottom: 3
                            })
                            .borderRadius(3)
                            .backgroundColor('#e9e9e9')
                            .fontSize(12)
                            .visibility(score.examType ? Visibility.Visible : Visibility.None)
                            .fontColor(Color.Black)
                          Text(score.notes)
                            .padding({
                              left: 5,
                              right: 5,
                              top: 3,
                              bottom: 3
                            })
                            .borderRadius(3)
                            .backgroundColor('#e9e9e9')
                            .fontSize(12)
                            .visibility(score.notes ? Visibility.Visible : Visibility.None)
                            .fontColor(Color.Black)
                          if (score.gradePoint?.toString().trim()) {
                            Text() {
                              Span($r('app.string.gpa'))
                              Span(` ${score.gradePoint}`)
                            }.fontSize(13).opacity(0.8).fontColor(Color.Black)
                          }
                          if (score.ranking[0] && score.ranking[1]) {
                            Text() {
                              Span($r('app.string.ranking'))
                              Span(` ${score.ranking[0]}/${score.ranking[1]}`)
                            }.fontSize(13).opacity(0.8).fontColor(Color.Black)
                          }
                        }
                      }.alignItems(HorizontalAlign.Start)
                      Text(score.score).fontSize(25).fontWeight(FontWeight.Bold).fontColor(isFailedScore(score) ? $r('sys.color.warning') : Color.Black)
                    }
                    if(index < this.selectedScores.length - 1){
                      Stack().height(1)
                        .width('100%')
                        .opacity(0.1)
                        .margin({top: 8, bottom: 8})
                        .backgroundColor(Color.Black)
                    }
                  }, (item: ScoreItem, index: number) => `${item.id}:${index}`)
                }
              }.alignItems(HorizontalAlign.Start)
              .margin(16)
              Image($r('app.media.app_icon'))
                .offset({x: 40, y: 40})
                .width(200)
                .height(200)
                .opacity(0.4)

            }.width('100%')
            .backgroundColor(Color.White)
            .clip(true)
            .id('ShareScore')

          }
          .borderRadius(20)
          .clip(true)
          .border({width: 1, color: '#70707070'})
          .width('100%')
          SettingsClickItem({
            symbol: $r('sys.symbol.share'),
            message: $r('app.string.share'),
            isEnabled: !this.isSharing,
            onPress: () => {
              this.shareScores()
            }
          })
          SettingsClickItem({
            symbol: $r('sys.symbol.xmark'),
            message: $r('app.string.cancel'),
            onPress: ()=>{
              this.isSelect = true
            }
          })
        }.padding({bottom: 16})
        .margin({ left: 16, right: 16, top: 5 })
      }
      .width('100%')
      .scrollBar(BarState.Off)
      .contentStartOffset(18)
      .contentEndOffset(18)
      .linearGradientBlur(12, SHEET_EDGE_BLUR)
      .height('100%')
    }
  }
}
