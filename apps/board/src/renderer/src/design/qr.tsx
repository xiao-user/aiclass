/** 二维码：主进程算好的矩阵（每行一个 '0'/'1' 字符串），画成 SVG（不用图片，内容安全策略不用放行 data:）。 */
export function QrCode(props: { readonly rows: readonly string[]; readonly label: string }) {
  const size = props.rows.length;
  const quiet = 2;
  const cells: string[] = [];
  props.rows.forEach((row, y) => {
    for (let x = 0; x < row.length; x += 1) if (row[x] === '1') cells.push(`M${x + quiet} ${y + quiet}h1v1h-1z`);
  });
  return (
    <svg
      className="qr"
      viewBox={`0 0 ${size + quiet * 2} ${size + quiet * 2}`}
      role="img"
      aria-label={props.label}
      shapeRendering="crispEdges"
    >
      <rect width="100%" height="100%" fill="#fff" />
      <path d={cells.join('')} fill="#000" />
    </svg>
  );
}
