import { Pie, PieChart, Bar, BarChart, CartesianGrid, XAxis, YAxis } from 'recharts';
import { ChartContainer, ChartTooltip, ChartTooltipContent, type ChartConfig } from '@/components/ui/chart';

const accuracyConfig = {
  right: { label: '答对', color: 'var(--chart-2)' },
  wrong: { label: '答错', color: 'var(--muted)' },
} satisfies ChartConfig;
const distributionConfig = { count: { label: '人数', color: 'var(--primary)' } } satisfies ChartConfig;
const classDistributionConfig = {
  right: { label: '答对', color: 'var(--chart-2)' },
  wrong: { label: '答错', color: 'var(--chart-3)' },
  pending: { label: '未判定 / 迟交', color: 'var(--chart-4)' },
  missing: { label: '未提交', color: 'var(--chart-missing)' },
} satisfies ChartConfig;

export function ClassDistributionLegend() {
  return (
    <div className="exercise-chart-legend" aria-label="图表图例">
      {Object.entries(classDistributionConfig).map(([key, { label, color }]) => (
        <span key={key}>
          <i aria-hidden="true" style={{ backgroundColor: color }} />
          {label}
        </span>
      ))}
    </div>
  );
}

export interface ClassDistributionDatum {
  readonly label: string;
  readonly right: number;
  readonly wrong: number;
  readonly pending: number;
  readonly missing: number;
  readonly total: number;
}

export function AccuracyChart({ right, wrong }: { readonly right: number; readonly wrong: number }) {
  const total = right + wrong;
  if (!total) return null;
  return (
    <div
      className="exercise-accuracy"
      role="meter"
      aria-label="已判定作答正确率"
      aria-valuemin={0}
      aria-valuemax={100}
      aria-valuenow={Math.round((right / total) * 100)}
    >
      <ChartContainer config={accuracyConfig} className="accuracy-chart" aria-hidden="true">
        <PieChart accessibilityLayer={false}>
          <Pie
            data={[
              { name: 'right', value: right, fill: 'var(--color-right)' },
              { name: 'wrong', value: wrong, fill: 'var(--muted)' },
            ]}
            dataKey="value"
            nameKey="name"
            innerRadius="76%"
            outerRadius="100%"
            startAngle={90}
            endAngle={-270}
            strokeWidth={0}
            isAnimationActive={false}
          />
        </PieChart>
      </ChartContainer>
      <strong className="exercise-rate-value">{Math.round((right / total) * 100)}%</strong>
    </div>
  );
}
export function AnswerBarChart({
  answer,
  count,
  total,
  tone,
  label,
}: {
  readonly answer: string;
  readonly count: number;
  readonly total: number;
  readonly tone: 'success' | 'warning' | 'primary';
  readonly label: string;
}) {
  return (
    <ChartContainer
      config={distributionConfig}
      className="answer-bar-chart"
      role="img"
      aria-label={`作答 ${answer}：${count} 人，${label}`}
    >
      <BarChart
        accessibilityLayer
        data={[{ answer, count }]}
        layout="vertical"
        margin={{ top: 0, right: 0, bottom: 0, left: 0 }}
      >
        <XAxis type="number" hide domain={[0, Math.max(1, total)]} />
        <YAxis type="category" dataKey="answer" hide />
        <ChartTooltip cursor={false} content={<ChartTooltipContent hideLabel />} />
        <Bar
          dataKey="count"
          fill={`var(--${tone})`}
          background={{ fill: 'var(--muted)' }}
          radius={4}
          isAnimationActive={false}
        />
      </BarChart>
    </ChartContainer>
  );
}

export function ClassDistributionChart({
  data,
  ariaLabel,
}: {
  readonly data: readonly ClassDistributionDatum[];
  readonly ariaLabel: string;
}) {
  const percentages = data.map((entry) => ({
    label: entry.label,
    right: entry.total ? (entry.right / entry.total) * 100 : 0,
    wrong: entry.total ? (entry.wrong / entry.total) * 100 : 0,
    pending: entry.total ? (entry.pending / entry.total) * 100 : 0,
    missing: entry.total ? (entry.missing / entry.total) * 100 : 0,
  }));
  return (
    <ChartContainer config={classDistributionConfig} className="exercise-class-chart" role="img" aria-label={ariaLabel}>
      <BarChart
        accessibilityLayer
        data={percentages}
        margin={{ top: 8, right: 8, bottom: 0, left: -16 }}
        barCategoryGap="28%"
      >
        <CartesianGrid vertical={false} stroke="var(--border)" strokeDasharray="2 6" />
        <XAxis
          dataKey="label"
          axisLine={false}
          tickLine={false}
          tickMargin={10}
          tick={{ fill: 'var(--muted-foreground)' }}
        />
        <YAxis
          domain={[0, 100]}
          ticks={[0, 25, 50, 75, 100]}
          axisLine={false}
          tickLine={false}
          tick={{ fill: 'var(--muted-foreground)' }}
          tickFormatter={(value: number) => `${value}%`}
        />
        <ChartTooltip cursor={{ fill: 'var(--muted)' }} content={<ChartTooltipContent />} />
        {Object.keys(classDistributionConfig).map((key) => (
          <Bar
            key={key}
            dataKey={key}
            stackId="class"
            fill={`var(--color-${key})`}
            radius={key === 'missing' ? [5, 5, 0, 0] : 0}
            strokeWidth={0}
            isAnimationActive={false}
          />
        ))}
      </BarChart>
    </ChartContainer>
  );
}
