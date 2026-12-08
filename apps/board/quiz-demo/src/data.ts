export type Status = 'correct' | 'partial' | 'wrong' | 'blank' | 'pending'

export interface CropRect {
  /** Fractions of the source image, 0–1. */
  x: number
  y: number
  w: number
  h: number
}

export type QuickSource = 'screenshot' | 'paper'

export interface QuestionDef {
  type: string
  stem: string
  choices: string[]
  answer: string
  analysis: string[]
  difficulty: string
  knowledge: string
  /** Questions added in class via quick-add. Their content lives on a screenshot or on paper. */
  custom?: boolean
  source?: QuickSource
  /** Shared screenshot (data URL). Several questions may point at the same image. */
  image?: string
  crop?: CropRect
  /** The question number issued to students, as printed on their sheet. */
  label?: string
  /** What students look at when there is no image, e.g. 纸质教案. */
  reference?: string
}

export const allQuestions: QuestionDef[] = [{type:'简答题',stem:'穿破石是一种中药材，其为桑科植物小柘树的根。这类植物适应性强，耐寒耐贫瘠，根系发达，甚至能钻裂岩石，被誉为“自然界的破壁者”，具有极致的忍耐力和顽强的生命力。如果将穿破石献于名著中的人物，你会选择献给下面的谁？并结合名著相关内容，说明理由。',choices:['徐海东（《红星照耀中国》）','华子良（《红岩》）'],answer:'示例：我选择献给华子良。华子良为完成革命任务，在国民党监狱中装疯卖傻十余年，忍受非人折磨与误解，表面麻木呆滞，实则坚韧不屈，暗中积蓄力量，最终成功传递情报、协助越狱。其隐忍坚韧、于绝境中顽强求生的精神，与穿破石“耐寒耐贫瘠”“钻裂岩石”的生命力高度契合。',analysis:['本题考查名著人物分析。题干用“穿破石”比喻人物，将穿破石这种中药材献给名著中的一个人物：徐海东（来自《红星照耀中国》）或华子良（来自《红岩》）。穿破石被描述为具有极强的适应力、耐寒耐贫瘠、根系发达、能钻裂岩石，象征忍耐力和顽强的生命力，徐海东和华子良都具有这种精神品质，任选一人，结合名著内容，理由合理即可。','示例一：我选择献给徐海东。徐海东出身贫苦工人家庭，凭借顽强意志成长为革命将领。其经历与穿破石“耐寒耐贫瘠”的特性高度契合——红军长征时他率部在极端恶劣环境中转战，正如穿破石在贫瘠岩缝中生存。徐海东独创“迂回包围”战术打破国民党封锁（如劳山战役），带领红25军率先完成长征，为中央红军开辟道路，这种“破壁者”形象正是革命军队打破旧世界的象征。徐海东身负多处战伤仍坚持作战，部队减员90%仍保持战斗力，这种“根系发达”般的顽强生命力，与药材“能治病救人”的功能形成双重隐喻。','示例二：我选择华子良。穿破石“钻裂岩石”的特性与华子良在狱中“装疯潜伏十五年”的隐忍坚韧完美呼应。他在白公馆假装疯癫，忍受非人待遇，如同根系在岩缝中顽强生长，最终为越狱计划传递关键信息，体现了“破壁”的终极意义。华子良所处的渣滓洞集中营堪称“人性贫瘠之地”，特务的监视比岩石更冰冷窒息。而穿破石“耐寒耐贫瘠”的特性，正是他在绝境中保持清醒、用沉默对抗暴政的生动写照——如书中描写他“眼神浑浊却暗藏锋芒”。当华子良最终带领同志冲出牢笼时，其爆发力堪比穿破石顶开巨岩的瞬间。'],difficulty:'中等',knowledge:'《红岩》，人物形象概括分析'},
{type:'单选题',stem:'下列词语中，加点字的读音全部正确的一项是（　）',choices:['A. 酝酿（niàng）　贮蓄（zhù）','B. 莅临（wèi）　静谧（mì）','C. 确凿（zuó）　倜傥（tǎng）','D. 匿笑（nì）　粗犷（kuàng）'],answer:'A',analysis:['B 项“莅”应读 lì；C 项“凿”应读 záo；D 项“犷”应读 guǎng。注意形声字的声旁不能完全决定字音。'],difficulty:'容易',knowledge:'常用汉字字音'},
{type:'单选题',stem:'下列句子中，成语使用恰当的一项是（　）',choices:['A. 他把书桌整理得井井有条。','B. 他取得了好成绩，真是不可救药。','C. 春天来了，校园里人迹罕至，到处都是欢声笑语。','D. 她讲述自己的亲身经历，却说得不耻下问。'],answer:'A',analysis:['“井井有条”形容条理分明，符合语境。其余选项中的成语与句意或语境不符。'],difficulty:'容易',knowledge:'成语辨析'},
{type:'填空题',stem:'请补写下列名句。（1）海日生残夜，________。（2）________，断肠人在天涯。',choices:[],answer:'（1）江春入旧年　（2）夕阳西下',analysis:['第一句出自王湾《次北固山下》，第二句出自马致远《天净沙·秋思》。注意“春”“夕”的书写。'],difficulty:'容易',knowledge:'古诗词积累'},
{type:'简答题',stem:'阅读《陋室铭》中的句子：“斯是陋室，惟吾德馨。”请解释“馨”的含义，并说明作者表达的人生态度。',choices:[],answer:'馨：这里指品德高尚。作者借陋室表达安贫乐道、不慕荣利的志趣。',analysis:['“惟吾德馨”是全文主旨所在。“陋”与“德馨”形成对比，表现作者对高洁人格的追求。','作答时应先解释词义，再结合全文的托物言志手法分析作者的态度。'],difficulty:'中等',knowledge:'文言实词、托物言志'},
{type:'简答题',stem:'“山重水复疑无路，柳暗花明又一村。”这两句诗描绘了怎样的景象？蕴含了怎样的哲理？',choices:[],answer:'描绘山水曲折、似乎无路可走，却忽见柳绿花明、村落出现的景象；说明在困境中坚持探索，往往能迎来新的转机。',analysis:['前句写疑惑与困顿，后句写豁然开朗，形成鲜明的转折。答题需要兼顾画面描述和哲理概括。'],difficulty:'中等',knowledge:'诗歌画面与情感'},
{type:'简答题',stem:'阅读下面的文字：雨停了，母亲仍站在门口，手里握着一把旧伞。她没有催促，只是望着巷口。直到我出现，她才轻轻把伞收起来。请赏析“轻轻”一词的表达效果。',choices:[],answer:'“轻轻”写出了母亲收伞时动作的轻柔，表现她见到孩子平安归来后的安心，也含蓄地传达了母亲细腻、克制的关爱。',analysis:['结合具体语境分析副词对动作的修饰作用，再联系人物的心理与情感。避免脱离文本，仅回答“生动形象”。'],difficulty:'中等',knowledge:'词语赏析、人物情感'},
{type:'简答题',stem:'学校开展“书香校园”活动，请为班级图书角拟写一条宣传标语。要求主题明确、语言简洁，不超过20字。',choices:[],answer:'示例：让阅读成为习惯，让书香浸润成长。',analysis:['标语应紧扣阅读主题，具有号召力，字数符合要求。可采用对偶、对比等修辞增强表达效果。'],difficulty:'容易',knowledge:'语言表达与应用'},
{type:'简答题',stem:'阅读片段：小时候，我总觉得父亲的脚步很慢。后来离家求学，才发现他每一次放慢脚步，都是为了等我。请分析这段文字中“慢”的含义变化及其表达作用。',choices:[],answer:'小时候的“慢”指父亲走路的速度；后来认识到“慢”是父亲有意等待自己的表现，体现了父爱的深沉，也表现了“我”理解父亲的成长过程。',analysis:['抓住“小时候”与“后来”的时间对照，理解同一个词在不同阶段的含义。','从内容上分析父爱与成长，从表达上说明对比手法如何突出主题。'],difficulty:'较难',knowledge:'词语含义、主题理解'},
{type:'作文题',stem:'阅读材料：“真正的成长，不只是走得更远，也是在一次次选择中认识自己。”请围绕“成长中的选择”拟定一个作文标题，并简述立意。',choices:[],answer:'示例：《那一次，我选择了坚持》。通过一次遇到困难却没有放弃的经历，写出自己在选择中逐渐认识责任与坚持的意义。',analysis:['审题时应明确“成长”与“选择”之间的关系，围绕具体事件展开，而不是泛泛讨论成长。','立意应体现选择带来的认识变化，标题与主题保持一致。'],difficulty:'较难',knowledge:'材料作文审题立意'}];

export interface Question extends QuestionDef {
  originalIndex: number
  /** Display number within its practice (1-based). */
  no: number
  ai: boolean
}

export interface Student {
  name: string
  group: number
  seconds: number
  results: Status[]
  finalResults: Status[]
}

export interface StatusDef {
  key: Status
  label: string
  color: string
}

export const statusDefs: StatusDef[] = [
  { key: 'correct', label: '答对', color: 'var(--color-correct)' },
  { key: 'partial', label: '部分对', color: 'var(--color-partial)' },
  { key: 'wrong', label: '答错', color: 'var(--color-wrong)' },
  { key: 'blank', label: '未提交', color: 'var(--color-blank)' },
  { key: 'pending', label: 'AI批改中', color: 'var(--color-pending)' },
]

// ---- Question registry: bundled questions plus ones added in class ----
const customQuestions = new Map<number, QuestionDef>()
export const getQuestion = (id: number): QuestionDef => customQuestions.get(id) ?? allQuestions[id]
export const registerQuestion = (id: number, def: QuestionDef) => void customQuestions.set(id, def)
export const unregisterQuestion = (id: number) => void customQuestions.delete(id)

export const isSingleChoice = (q: Pick<QuestionDef, 'type'>) => q.type === '单选题' || q.type === '判断题'
/** Human readable reference answer: judge answers map back to their option text. */
export const answerLabel = (q: QuestionDef) =>
  q.type === '判断题' ? (q.choices[q.answer.charCodeAt(0) - 65] ?? q.answer) : q.answer

// Fixtures only. Status is per submitted response, not per question.
const aiIndices = new Set([0, 4, 5])
/** Questions that go through AI grading. */
export const isAiQuestion = (id: number) => aiIndices.has(id)
export const groupSizes = [9, 8, 8, 8, 8]
export const N = groupSizes.reduce((a, b) => a + b, 0)
const targets = [23, 36, 34, 32, 27, 29, 25, 35, 19, 21]
const blanks = [5, 4, 5, 4, 6, 5, 7, 4, 8, 7]
// Questions added in class have no hand-tuned numbers; derive stable ones from the id.
const targetFor = (pos: number) => targets[pos] ?? 14 + ((pos * 11) % 24)
const blankFor = (pos: number) => blanks[pos] ?? 3 + (pos % 4)

const groupOf = (index: number) => {
  let offset = 0
  for (let i = 0; i < groupSizes.length; i++) {
    if (index < offset + groupSizes[i]) return i + 1
    offset += groupSizes[i]
  }
  return groupSizes.length
}

/**
 * Deterministic per question: the same question id always yields the same results,
 * so answering questions one at a time and merging them gives a stable report.
 */
export function createFixture(ids: number[], nos: number[] = ids.map((_, k) => k + 1), graded: number[] = []) {
  const questions: Question[] = ids.map((i, k) => ({ ...getQuestion(i), originalIndex: i, no: nos[k], ai: aiIndices.has(i) }))
  const students: Student[] = Array.from({ length: N }, (_, i) => ({
    name: `学生${String(i + 1).padStart(2, '0')}`,
    group: groupOf(i),
    seconds: i === 3 ? 7 : 68 + ((i * 37 + 13) % 211),
    results: Array(questions.length).fill('blank'),
    finalResults: Array(questions.length).fill('blank'),
  }))
  questions.forEach((q, j) => {
    const pos = q.originalIndex
    const order = Array.from({ length: N - 3 }, (_, k) => k + 3).sort(
      (a, b) => ((a * 17 + pos * 11 + a * a * pos * 3) % 97) - ((b * 17 + pos * 11 + b * b * pos * 3) % 97),
    )
    order.forEach((idx, r) => {
      const result: Status =
        r < targetFor(pos)
          ? 'correct'
          : r >= order.length - (blankFor(pos) - 3)
            ? 'blank'
            : q.ai && idx % 4 === 0
              ? 'partial'
              : 'wrong'
      students[idx].finalResults[j] = result
      const isPending =
        result !== 'blank' &&
        q.ai &&
        !graded.includes(q.originalIndex) &&
        (idx === 3 || (pos === 0 ? idx % 5 !== 0 : pos === 4 ? idx % 3 === 1 : idx % 4 === 0))
      students[idx].results[j] = isPending ? 'pending' : result
    })
  })
  return { questions, students }
}

export type Counts = Record<Status, number>

export function countFor(students: Student[], j: number): Counts {
  const c: Counts = { correct: 0, partial: 0, wrong: 0, blank: 0, pending: 0 }
  students.forEach((s) => c[s.results[j]]++)
  return c
}

export const percentage = (a: number, b: number) => (b ? Math.round((a / b) * 100) : 0)
export const rateText = (a: number, b: number) => (b ? `${percentage(a, b)}%` : '--')
export const fmtTime = (s: number) =>
  `${String(Math.floor(s / 60)).padStart(2, '0')}:${String(s % 60).padStart(2, '0')}`
export const fmtDuration = (s: number) =>
  s < 60 ? `${s}秒` : `${Math.floor(s / 60)}分${String(s % 60).padStart(2, '0')}秒`

export interface Bucket {
  key: string
  label: string
  color: string
  correct?: boolean
  names: string[]
}

export function makeDetailBuckets(q: Question, index: number, students: Student[]): Bucket[] {
  const c = countFor(students, index)
  if (!isSingleChoice(q))
    return statusDefs
      .filter((x) => x.key !== 'pending' || c.pending)
      .map((x) => ({ ...x, names: students.filter((s) => s.results[index] === x.key).map((s) => s.name) }))
  const color = (k: Status) => statusDefs.find((s) => s.key === k)!.color
  const options: Bucket[] = q.choices.map((_, i) => {
    const letter = String.fromCharCode(65 + i)
    const correct = letter === q.answer
    return { key: letter, label: letter, color: color(correct ? 'correct' : 'wrong'), correct, names: [] }
  })
  const notSubmitted: Bucket = { key: 'blank', label: '未提交', color: color('blank'), names: [] }
  const wrongOptions = options.filter((x) => !x.correct)
  students.forEach((s, i) => {
    const outcome = s.results[index]
    if (outcome === 'blank') return void notSubmitted.names.push(s.name)
    const choice = outcome === 'correct' ? options.find((x) => x.correct) : wrongOptions[(i + index * 2) % wrongOptions.length]
    choice?.names.push(s.name)
  })
  return [...options, notSubmitted]
}

// ---- Image answers for subjective questions ----
import a1 from './assets/answers/a1.jpg'
import a2 from './assets/answers/a2.jpg'
import a3 from './assets/answers/a3.jpg'
import a4 from './assets/answers/a4.jpg'

const answerImages = [a1, a2, a3, a4]
// Phones are held every which way; simulate the orientation the photo arrived in.
const capturedRotations = [0, 0, 90, 0, -90, 0, 180, 90, 0, 0, -90, 0]

export const isSubjective = (q: QuestionDef) => q.type === '简答题' || q.type === '作文题'

export interface Submission {
  name: string
  status: Status
  src: string
  /** Rotation the photo was captured with; teacher rotation is applied on top. */
  baseRot: number
  submittedAt: number
}

export function submissionsFor(q: Question, j: number, students: Student[]): Submission[] {
  return students
    .map((s, i) => ({ s, i }))
    .filter(({ s }) => s.results[j] !== 'blank')
    .map(({ s, i }) => ({
      name: s.name,
      status: s.results[j],
      src: answerImages[(i + q.originalIndex) % answerImages.length],
      baseRot: capturedRotations[(i * 7 + q.originalIndex * 3) % capturedRotations.length],
      submittedAt: s.seconds,
    }))
}
