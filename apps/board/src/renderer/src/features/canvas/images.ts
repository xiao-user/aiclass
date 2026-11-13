// 图片 → data URL（Excalidraw 的图片元素要 data URL）。中枢的图走 app://board/files/，同源，画到 canvas 上不会被污染。

export function svgDataUrl(svg: string): string {
  const bytes = new TextEncoder().encode(svg);
  let binary = '';
  // 分块转：一次把几十万个参数展开给 fromCharCode 会爆栈（学生笔迹多的时候）
  for (let i = 0; i < bytes.length; i += 0x8000) binary += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
  return `data:image/svg+xml;base64,${btoa(binary)}`;
}

export async function imageDataUrl(url: string): Promise<{ dataUrl: string; width: number; height: number }> {
  const image = new Image();
  image.src = url;
  await image.decode();
  const canvas = document.createElement('canvas');
  canvas.width = image.naturalWidth;
  canvas.height = image.naturalHeight;
  canvas.getContext('2d')!.drawImage(image, 0, 0);
  return { dataUrl: canvas.toDataURL('image/png'), width: image.naturalWidth, height: image.naturalHeight };
}
