// FontFace 的来源列表里去掉网上的地址。Excalidraw 总在本地地址后面再加一个 CDN 备用地址；
// 内容安全策略会拦下它，但 Chrome 对列表里每个被拦的地址都报一条错（本地那个明明加载成功了），
// 一打开画布就是几百条，真问题会被淹没。只留本地地址；全是网上地址时原样返回（让它照常失败、照常报错）。

export function stripRemoteSources(source: string): string {
  const parts = source.split(/,\s*(?=url\()/);
  const local = parts.filter((part) => !/^url\(\s*["']?https?:/i.test(part.trim()));
  return local.length > 0 && local.length < parts.length ? local.join(', ') : source;
}
