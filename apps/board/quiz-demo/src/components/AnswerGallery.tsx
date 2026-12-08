import { useEffect, useMemo, useRef, useState } from "react";
import {
  Check,
  ChevronLeft,
  ChevronRight,
  FlipHorizontal2,
  Link2,
  Maximize2,
  Minimize2,
  RotateCcw,
  RotateCw,
  Star,
  X,
  ZoomIn,
} from "lucide-react";
import { type Question, type Status, type Submission, fmtTime, statusDefs } from "../data";
import {
  type Orientation,
  type Zoom,
  OrientedImage,
  ZoomPane,
  flipSign,
  identityZoom,
  normalizeDeg,
} from "./ImageViewer";
import { Avatar } from "./ui";

const MAX_COMPARE = 6;
const statusLabel = Object.fromEntries(statusDefs.map((s) => [s.key, s])) as Record<
  Status,
  (typeof statusDefs)[number]
>;

type Filter = "all" | "excellent" | Status;

interface Props {
  question: Question;
  submissions: Submission[];
  views: Record<string, Orientation>;
  excellent: Set<string>;
  onView: (name: string, v: Orientation) => void;
  onToggleExcellent: (name: string) => void;
  onClose: () => void;
}

export const totalRotation = (sub: Submission, v?: Orientation) => sub.baseRot + (v?.rot ?? 0);

export default function AnswerGallery({
  question,
  submissions,
  views,
  excellent,
  onView,
  onToggleExcellent,
  onClose,
}: Props) {
  const [filter, setFilter] = useState<Filter>("all");
  const [selected, setSelected] = useState<string[]>([]);
  const [viewer, setViewer] = useState<{ mode: "view" | "compare"; viewed: string } | null>(null);
  const [limitHint, setLimitHint] = useState(false);

  const list = useMemo(
    () =>
      submissions.filter((s) =>
        filter === "all"
          ? true
          : filter === "excellent"
            ? excellent.has(s.name)
            : s.status === filter,
      ),
    [submissions, filter, excellent],
  );
  const byName = useMemo(
    () => Object.fromEntries(submissions.map((s) => [s.name, s])),
    [submissions],
  );

  const filters: { key: Filter; label: string; n: number }[] = [
    { key: "all" as Filter, label: "全部", n: submissions.length },
    {
      key: "excellent" as Filter,
      label: "优秀作答",
      n: submissions.filter((s) => excellent.has(s.name)).length,
    },
    ...(["correct", "partial", "wrong", "pending"] as Status[]).map((k) => ({
      key: k as Filter,
      label: statusLabel[k].label,
      n: submissions.filter((s) => s.status === k).length,
    })),
  ].filter((f) => f.key === "all" || f.n > 0);

  const flashLimit = () => {
    setLimitHint(true);
    window.setTimeout(() => setLimitHint(false), 1800);
  };
  const toggleSelect = (name: string) =>
    setSelected((prev) => {
      if (prev.includes(name)) return prev.filter((n) => n !== name);
      if (prev.length >= MAX_COMPARE) {
        flashLimit();
        return prev;
      }
      return [...prev, name];
    });

  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      if (e.key === "Escape" && !viewer) onClose();
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [viewer, onClose]);

  return (
    <div
      role="dialog"
      aria-modal="true"
      aria-labelledby="gallery-title"
      className="animate-rise fixed inset-0 z-40 flex flex-col bg-canvas"
    >
      <main className="scrollbar-thin min-h-0 flex-1 overflow-y-auto overscroll-contain">
        <div className="mx-auto max-w-[1480px] px-5 pt-8 pb-12 md:px-8">
          <div className="flex flex-wrap items-end justify-between gap-6">
            <div className="flex items-start gap-5">
              <span className="font-serif text-[52px] leading-none font-semibold">
                {String(question.no).padStart(2, "0")}
              </span>
              <div className="max-w-[760px]">
                <h1 id="gallery-title" className="text-xl font-semibold">
                  全部作答{" "}
                  <span className="ml-1 text-base font-normal text-muted">
                    {submissions.length} 份
                  </span>
                </h1>
                <p className="mt-1.5 line-clamp-2 text-sm leading-6 text-muted">{question.stem}</p>
              </div>
            </div>
            <div className="no-scrollbar -mx-1 flex max-w-full gap-2 overflow-x-auto px-1">
              {filters.map((f) => (
                <button
                  key={f.key}
                  type="button"
                  onClick={() => setFilter(f.key)}
                  aria-pressed={filter === f.key}
                  className={`flex items-center gap-1.5 rounded-full px-4 py-2 text-sm font-medium whitespace-nowrap transition ${
                    filter === f.key
                      ? "bg-ink text-white"
                      : "bg-white text-ink-2 ring-1 ring-line ring-inset hover:ring-faint"
                  }`}
                >
                  {f.key === "excellent" && (
                    <Star
                      className={`size-3.5 ${filter === f.key ? "fill-current" : "fill-partial text-partial"}`}
                    />
                  )}
                  {f.label}
                  <span className="tabular-nums opacity-60">{f.n}</span>
                </button>
              ))}
            </div>
          </div>

          {list.length ? (
            <ul className="mt-7 grid grid-cols-[repeat(auto-fill,minmax(200px,1fr))] gap-4">
              {list.map((s) => {
                const order = selected.indexOf(s.name);
                const isSel = order >= 0;
                const isExc = excellent.has(s.name);
                const st = statusLabel[s.status];
                return (
                  <li
                    key={s.name}
                    className={`group relative overflow-hidden rounded-[22px] border bg-white shadow-card transition ${
                      isSel ? "border-accent ring-4 ring-accent/20" : "border-line hover:shadow-pop"
                    }`}
                  >
                    <button
                      type="button"
                      onClick={() => setViewer({ mode: "view", viewed: s.name })}
                      aria-label={`查看 ${s.name} 的作答`}
                      className="relative block aspect-[3/4] w-full bg-line-2"
                    >
                      <OrientedImage
                        src={s.src}
                        rotation={totalRotation(s, views[s.name])}
                        flip={!!views[s.name]?.flip}
                        className="absolute inset-2"
                      />
                      <span
                        className="absolute top-3 left-3 rounded-full px-2.5 py-1 text-[11px] font-semibold text-white shadow-sm"
                        style={{ background: st.color }}
                      >
                        {st.label}
                      </span>
                    </button>
                    <button
                      type="button"
                      onClick={() => toggleSelect(s.name)}
                      aria-pressed={isSel}
                      aria-label={`${isSel ? "取消选择" : "选择"} ${s.name} 用于对比`}
                      className="absolute top-1.5 right-1.5 grid size-11 place-items-center"
                    >
                      <span
                        className={`grid size-7 place-items-center rounded-full text-xs font-semibold ring-2 ring-white transition ${
                          isSel
                            ? "bg-accent text-white"
                            : "bg-ink/35 text-transparent backdrop-blur-sm group-hover:bg-ink/55"
                        }`}
                      >
                        {isSel ? order + 1 : <Check className="size-3.5 text-white/80" />}
                      </span>
                    </button>
                    <div className="flex items-center gap-2.5 px-3.5 py-3">
                      <Avatar name={s.name} className="size-7 text-[11px]" />
                      <span className="flex-1 truncate text-sm font-medium">{s.name}</span>
                      {isExc && (
                        <Star className="size-4 fill-partial text-partial" aria-label="优秀作答" />
                      )}
                      <span className="text-xs text-muted tabular-nums">
                        {fmtTime(s.submittedAt)}
                      </span>
                    </div>
                  </li>
                );
              })}
            </ul>
          ) : (
            <p className="py-24 text-center text-sm text-muted">暂无符合条件的作答</p>
          )}
        </div>
      </main>

      <footer className="relative z-10 border-t border-line bg-paper/90 backdrop-blur-xl">
        <div className="mx-auto flex min-h-16 max-w-[1480px] flex-wrap items-center justify-between gap-3 px-5 py-3 md:px-8">
          <div className="flex min-h-10 items-center gap-2">
            {selected.length > 0 && (
              <>
                <span
                  className={`text-sm tabular-nums ${limitHint ? "font-semibold text-wrong" : "text-muted"}`}
                >
                  {limitHint ? `最多同屏 ${MAX_COMPARE} 人` : `已选 ${selected.length}`}
                </span>
                <button
                  type="button"
                  onClick={() => setSelected([])}
                  aria-label="清除选择"
                  className="grid size-9 place-items-center rounded-full text-ink-2 transition hover:bg-line-2"
                >
                  <X className="size-4" />
                </button>
                <button
                  type="button"
                  onClick={() =>
                    setViewer({
                      mode: selected.length > 1 ? "compare" : "view",
                      viewed: selected[0],
                    })
                  }
                  className="animate-rise rounded-full bg-accent px-5 py-2 text-sm font-semibold text-white shadow-[0_6px_16px_-6px_rgb(47_107_255/0.7)] transition hover:brightness-110"
                >
                  {selected.length > 1 ? `对比 ${selected.length} 人` : "查看"}
                </button>
              </>
            )}
          </div>

          <button
            type="button"
            onClick={onClose}
            className="flex items-center gap-1.5 rounded-full px-4 py-2 text-sm font-medium text-ink-2 transition hover:bg-line-2 hover:text-ink"
          >
            <X className="size-4" /> 关闭
          </button>
        </div>
      </footer>

      {viewer && (
        <Viewer
          initialMode={viewer.mode}
          initialViewed={viewer.viewed}
          pool={list}
          byName={byName}
          views={views}
          excellent={excellent}
          selected={selected}
          onSelected={setSelected}
          onView={onView}
          onToggleExcellent={onToggleExcellent}
          onClose={() => setViewer(null)}
        />
      )}
    </div>
  );
}

const gridFor = (n: number) =>
  n <= 1
    ? "grid-cols-1"
    : n === 2
      ? "grid-cols-2"
      : n === 3
        ? "grid-cols-3"
        : n === 4
          ? "grid-cols-2 grid-rows-2"
          : "grid-cols-3 grid-rows-2";

/**
 * One viewer, two screens:
 *  - 点选查看: shows the student you tapped. Tapping another thumbnail just switches.
 *  - 选中的:   shows everyone ticked via the corner checkbox, side by side (up to 6).
 * Ticking a box while viewing one student pulls that student into the comparison, so the
 * second tick is enough to start comparing. The two screens never overwrite each other.
 */
function Viewer({
  initialMode,
  initialViewed,
  pool,
  byName,
  views,
  excellent,
  selected,
  onSelected,
  onView,
  onToggleExcellent,
  onClose,
}: {
  initialMode: "view" | "compare";
  initialViewed: string;
  pool: Submission[];
  byName: Record<string, Submission>;
  views: Record<string, Orientation>;
  excellent: Set<string>;
  selected: string[];
  onSelected: (next: string[]) => void;
  onView: (name: string, v: Orientation) => void;
  onToggleExcellent: (name: string) => void;
  onClose: () => void;
}) {
  const [mode, setMode] = useState(initialMode);
  const [viewed, setViewed] = useState(initialViewed);
  const [zooms, setZooms] = useState<Record<string, Zoom>>({});
  const [linked, setLinked] = useState(false);
  const [focus, setFocus] = useState<string | null>(null);
  const [limitHint, setLimitHint] = useState(false);

  const compare = mode === "compare" && selected.length > 0;
  const set = compare ? selected : [viewed];
  const shown = focus && set.includes(focus) ? [focus] : set;
  const multi = compare && selected.length > 1;

  const flashLimit = () => {
    setLimitHint(true);
    window.setTimeout(() => setLimitHint(false), 1800);
  };

  const view = (name: string) => {
    setViewed(name);
    setMode("view");
    setFocus(null);
  };

  /** Corner checkbox. */
  const check = (name: string) => {
    const on = selected.includes(name);
    // While viewing one student, whoever is on screen joins the comparison.
    const base =
      mode === "view" && name !== viewed && !selected.includes(viewed)
        ? [...selected, viewed]
        : selected;
    const next = on ? base.filter((n) => n !== name) : [...base, name];
    if (next.length > MAX_COMPARE) return flashLimit();
    onSelected(next);
    if (next.length >= 2) setMode("compare");
    else if (mode === "compare") view(next[0] ?? viewed);
  };

  const remove = (name: string) => {
    const next = selected.filter((n) => n !== name);
    onSelected(next);
    if (next.length <= 1) view(next[0] ?? viewed);
    setFocus(null);
  };

  const step = (dir: 1 | -1) => {
    if (compare || !pool.length) return;
    const i = pool.findIndex((x) => x.name === viewed);
    setViewed(pool[(i + dir + pool.length) % pool.length].name);
  };

  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      if (e.key === "Escape") {
        e.stopPropagation();
        if (focus) setFocus(null);
        else onClose();
      } else if (e.key === "ArrowRight") step(1);
      else if (e.key === "ArrowLeft") step(-1);
    };
    window.addEventListener("keydown", onKey, true);
    return () => window.removeEventListener("keydown", onKey, true);
  });

  const setZoom = (name: string, z: Zoom) =>
    setZooms((prev) =>
      linked && multi ? Object.fromEntries(set.map((n) => [n, z])) : { ...prev, [name]: z },
    );

  return (
    <div
      role="dialog"
      aria-modal="true"
      aria-label="作答查看"
      className="animate-rise fixed inset-0 z-50 flex flex-col bg-[#0a1222] text-white"
    >
      <div className={`grid min-h-0 flex-1 gap-2 p-2 md:gap-3 md:p-3 ${gridFor(shown.length)}`}>
        {shown.map((name) => {
          const sub = byName[name];
          if (!sub) return null;
          const v = views[name] ?? { rot: 0, flip: false };
          const z = zooms[name] ?? identityZoom;
          const isExc = excellent.has(name);
          const st = statusLabel[sub.status];
          return (
            <section
              key={name}
              aria-label={`${name} 的作答`}
              className="@container relative min-h-0 overflow-hidden rounded-2xl bg-[#121c31] ring-1 ring-white/5"
            >
              <ZoomPane
                src={sub.src}
                rotation={totalRotation(sub, v)}
                flip={v.flip}
                zoom={z}
                onZoom={(nz) => setZoom(name, nz)}
                onRotate={(delta) => onView(name, { ...v, rot: v.rot + delta })}
                onSwipe={!compare && pool.length > 1 ? step : undefined}
                alt={`${name} 的作答图片`}
              />

              <header className="pointer-events-none absolute inset-x-0 top-0 bg-gradient-to-b from-[#0a1222]/85 to-transparent p-3 md:p-4">
                <div className="flex min-w-0 items-center gap-2.5">
                  <Avatar name={name} className="size-8 text-xs" />
                  <div className="min-w-0">
                    <div className="truncate text-[15px] font-semibold">{name}</div>
                    <div className="flex items-center gap-1.5 text-xs text-white/60">
                      <i className="size-1.5 rounded-full" style={{ background: st.color }} />
                      {st.label} · {fmtTime(sub.submittedAt)}
                    </div>
                  </div>
                </div>
              </header>

              <div className="pointer-events-none absolute inset-x-0 bottom-0 flex justify-center p-3">
                <div className="pointer-events-auto flex max-w-full flex-wrap items-center justify-center gap-0.5 rounded-[22px] bg-[#0a1222]/85 p-1 ring-1 ring-white/10 backdrop-blur">
                  <PaneIcon
                    label="向左旋转"
                    onClick={() => onView(name, { ...v, rot: v.rot - 90 * flipSign(v.flip) })}
                  >
                    <RotateCcw className="size-4" />
                  </PaneIcon>
                  <PaneIcon
                    label="向右旋转"
                    onClick={() => onView(name, { ...v, rot: v.rot + 90 * flipSign(v.flip) })}
                  >
                    <RotateCw className="size-4" />
                  </PaneIcon>
                  <PaneIcon
                    label="水平翻转"
                    active={v.flip}
                    onClick={() => onView(name, { ...v, flip: !v.flip })}
                  >
                    <FlipHorizontal2 className="size-4" />
                  </PaneIcon>
                  <AngleControl
                    angle={flipSign(v.flip) * totalRotation(sub, v)}
                    onChange={(a) => {
                      // Take the short way round so the image never spins a full turn.
                      const cur = flipSign(v.flip) * totalRotation(sub, v);
                      const target = cur + normalizeDeg(a - cur);
                      onView(name, { ...v, rot: flipSign(v.flip) * target - sub.baseRot });
                    }}
                  />
                  <button
                    type="button"
                    onClick={() => setZoom(name, z.s > 1 ? identityZoom : { s: 2, x: 0, y: 0 })}
                    className="flex h-9 min-w-14 items-center justify-center gap-1 rounded-full px-2 text-xs font-semibold text-white/80 tabular-nums transition hover:bg-white/10"
                    aria-label={z.s > 1 ? "还原缩放" : "放大"}
                  >
                    <ZoomIn className="size-3.5" />
                    {Math.round(z.s * 100)}%
                  </button>
                  <span className="mx-1 h-4 w-px bg-white/15" />
                  <button
                    type="button"
                    onClick={() => onToggleExcellent(name)}
                    aria-pressed={isExc}
                    aria-label={isExc ? "取消优秀作答" : "标为优秀"}
                    className={`flex h-9 items-center gap-1.5 rounded-full px-3 text-xs font-semibold transition ${
                      isExc ? "bg-partial text-white" : "text-white/85 hover:bg-white/10"
                    }`}
                  >
                    <Star className={`size-4 ${isExc ? "fill-current" : ""}`} />
                    <span className="hidden @md:inline">{isExc ? "优秀作答" : "标为优秀"}</span>
                  </button>
                  {multi && (
                    <>
                      <PaneIcon
                        label={focus ? "还原" : "放大此格"}
                        onClick={() => setFocus(focus ? null : name)}
                      >
                        {focus ? (
                          <Minimize2 className="size-4" />
                        ) : (
                          <Maximize2 className="size-4" />
                        )}
                      </PaneIcon>
                      {!focus && (
                        <PaneIcon label="移出对比" onClick={() => remove(name)}>
                          <X className="size-4" />
                        </PaneIcon>
                      )}
                    </>
                  )}
                </div>
              </div>
            </section>
          );
        })}
      </div>

      <footer className="border-t border-white/10 px-4 pt-3 pb-3 md:px-6">
        <div className="flex flex-wrap items-center gap-x-4 gap-y-2">
          <div
            role="tablist"
            aria-label="显示方式"
            className="flex rounded-full bg-white/8 p-1 ring-1 ring-white/10"
          >
            <button
              type="button"
              role="tab"
              aria-selected={!compare}
              onClick={() => view(viewed)}
              className={`rounded-full px-4 py-2 text-sm font-semibold transition ${!compare ? "bg-white text-ink" : "text-white/75 hover:text-white"}`}
            >
              点选查看
            </button>
            <button
              type="button"
              role="tab"
              aria-selected={compare}
              disabled={!selected.length}
              onClick={() => setMode("compare")}
              className={`flex items-center gap-2 rounded-full px-4 py-2 text-sm font-semibold transition disabled:opacity-35 ${
                compare ? "bg-accent text-white" : "text-white/75 hover:text-white"
              }`}
            >
              选中的
              <span
                className={`rounded-full px-1.5 text-xs tabular-nums ${compare ? "bg-white/20" : "bg-white/10"}`}
              >
                {selected.length}
              </span>
            </button>
          </div>

          {compare
            ? multi && (
                <div className="flex items-center gap-2">
                  <DarkButton active={linked} onClick={() => setLinked((v) => !v)}>
                    <Link2 className="size-4" /> 联动缩放
                  </DarkButton>
                </div>
              )
            : pool.length > 1 && (
                <div className="flex items-center gap-1">
                  <DarkButton onClick={() => step(-1)} label="上一份">
                    <ChevronLeft className="size-5" />
                  </DarkButton>
                  <DarkButton onClick={() => step(1)} label="下一份">
                    <ChevronRight className="size-5" />
                  </DarkButton>
                </div>
              )}

          <div className="ml-auto flex items-center gap-2">
            {limitHint && (
              <span className="text-sm font-semibold text-[#ff8a80]">
                最多同屏 {MAX_COMPARE} 人
              </span>
            )}
            {selected.length > 0 && (
              <DarkButton onClick={() => onSelected([])} label="清除选择">
                清除选择
              </DarkButton>
            )}
            <DarkButton
              onClick={() => {
                setZooms({});
                setFocus(null);
              }}
            >
              复位
            </DarkButton>
            <button
              type="button"
              onClick={onClose}
              className="flex items-center gap-1.5 rounded-full bg-white px-5 py-2 text-sm font-semibold text-ink transition hover:bg-white/90"
            >
              <X className="size-4" /> 退出
            </button>
          </div>
        </div>

        <div
          role="group"
          aria-label="学生作答"
          className="no-scrollbar mt-3 flex items-center gap-2.5 overflow-x-auto py-1"
        >
          {pool.map((s) => {
            const order = selected.indexOf(s.name);
            const isSel = order >= 0;
            const isViewed = !compare && s.name === viewed;
            const v = views[s.name];
            return (
              <div
                key={s.name}
                className={`relative h-[76px] w-[58px] shrink-0 overflow-hidden rounded-xl bg-[#121c31] transition ${
                  isViewed
                    ? "ring-2 ring-white"
                    : isSel
                      ? "ring-2 ring-accent"
                      : "opacity-75 ring-1 ring-white/10 hover:opacity-100"
                }`}
              >
                <button
                  type="button"
                  onClick={() => view(s.name)}
                  aria-label={`查看 ${s.name}`}
                  aria-current={isViewed || undefined}
                  className="absolute inset-0"
                >
                  <OrientedImage
                    src={s.src}
                    rotation={totalRotation(s, v)}
                    flip={!!v?.flip}
                    className="absolute inset-0.5"
                    animate={false}
                  />
                  <span className="absolute inset-x-0 bottom-0 truncate bg-[#0a1222]/80 px-0.5 text-center text-[10px] leading-5">
                    {s.name.replace("学生", "")}
                  </span>
                </button>
                <button
                  type="button"
                  onClick={() => check(s.name)}
                  aria-pressed={isSel}
                  aria-label={`${isSel ? "移出对比" : "加入对比"} ${s.name}`}
                  className="absolute top-0 right-0 grid size-9 place-items-start justify-items-end p-1"
                >
                  <span
                    className={`grid size-5 place-items-center rounded-full text-[10px] font-bold ring-1 ring-white/70 ${
                      isSel ? "bg-accent text-white" : "bg-[#0a1222]/55 text-transparent"
                    }`}
                  >
                    {isSel ? order + 1 : <Check className="size-3 text-white/80" />}
                  </span>
                </button>
              </div>
            );
          })}
        </div>
      </footer>
    </div>
  );
}

function PaneIcon({
  label,
  children,
  onClick,
  active,
}: {
  label: string;
  children: React.ReactNode;
  onClick: () => void;
  active?: boolean;
}) {
  return (
    <button
      type="button"
      aria-label={label}
      title={label}
      onClick={onClick}
      aria-pressed={active}
      className={`grid size-9 place-items-center rounded-full transition ${active ? "bg-accent text-white" : "text-white/80 hover:bg-white/10 hover:text-white"}`}
    >
      {children}
    </button>
  );
}

function DarkButton({
  children,
  onClick,
  active,
  label,
}: {
  children: React.ReactNode;
  onClick: () => void;
  active?: boolean;
  label?: string;
}) {
  return (
    <button
      type="button"
      onClick={onClick}
      aria-label={label}
      title={label}
      aria-pressed={active}
      className={`flex h-10 items-center gap-2 rounded-full px-4 text-sm font-medium transition ${
        active
          ? "bg-accent text-white"
          : "bg-white/8 text-white/85 ring-1 ring-white/10 hover:bg-white/15"
      }`}
    >
      {children}
    </button>
  );
}

/**
 * Shows the on-screen angle and lets the teacher dial in an exact value, for pages that were
 * photographed a few degrees off where a two-finger twist is too coarse.
 */
function AngleControl({ angle, onChange }: { angle: number; onChange: (angle: number) => void }) {
  const [open, setOpen] = useState(false);
  const ref = useRef<HTMLDivElement>(null);
  const shown = normalizeDeg(angle);
  const label = Number.isInteger(shown) ? shown : Math.round(shown * 10) / 10;

  useEffect(() => {
    if (!open) return;
    const close = (e: PointerEvent) => !ref.current?.contains(e.target as Node) && setOpen(false);
    document.addEventListener("pointerdown", close);
    return () => document.removeEventListener("pointerdown", close);
  }, [open]);

  const set = (a: number) => onChange(Math.max(-180, Math.min(180, a)));

  return (
    <div ref={ref} className="relative">
      <button
        type="button"
        onClick={() => setOpen((v) => !v)}
        aria-expanded={open}
        aria-label="设置旋转角度"
        className={`flex h-9 min-w-14 items-center justify-center rounded-full px-2.5 text-xs font-semibold tabular-nums transition ${
          open ? "bg-white/15 text-white" : "text-white/80 hover:bg-white/10"
        }`}
      >
        {label}°
      </button>
      {open && (
        <div className="animate-rise absolute bottom-full left-1/2 z-10 mb-2 w-[min(320px,80vw)] -translate-x-1/2 rounded-2xl bg-[#0a1222] p-4 shadow-pop ring-1 ring-white/10">
          <div className="flex items-center justify-between">
            <span className="text-sm font-semibold">旋转角度</span>
            <span className="text-lg font-semibold tabular-nums">{label}°</span>
          </div>
          <input
            type="range"
            min={-180}
            max={180}
            step={0.5}
            value={shown}
            onChange={(e) => set(Number(e.target.value))}
            aria-label="旋转角度"
            className="mt-3 h-8 w-full cursor-pointer accent-[#2f6bff]"
          />
          <div className="mt-2 flex items-center justify-between gap-2">
            <button
              type="button"
              onClick={() => set(shown - 1)}
              className="h-10 flex-1 rounded-full bg-white/10 text-sm font-semibold transition hover:bg-white/15"
            >
              −1°
            </button>
            <button
              type="button"
              onClick={() => set(Math.round(shown / 90) * 90)}
              className="h-10 flex-[1.4] rounded-full bg-white/10 text-sm font-semibold transition hover:bg-white/15"
            >
              取整 90°
            </button>
            <button
              type="button"
              onClick={() => set(shown + 1)}
              className="h-10 flex-1 rounded-full bg-white/10 text-sm font-semibold transition hover:bg-white/15"
            >
              +1°
            </button>
          </div>
        </div>
      )}
    </div>
  );
}
