export type CspMode = 'dev' | 'prod';
export type CspDelivery = 'header' | 'meta';

export const UI_STYLE_HASHES = [
  "'sha256-StEaX+se6YS7pqjzrzMIA0KaX9zF/8zAhvQXZAe5epY='",
  "'sha256-nzTgYzXYDNe6BAHiiI7NNlfK8n/auuOAhh2t92YvuXo='",
  "'sha256-47DEQpj8HBSa+/TImW+5JCeuQeRkm5NMpJWZG3hSuFU='",
] as const;

const BASE: Readonly<Record<string, readonly string[]>> = {
  'default-src': ["'none'"],
  'script-src': ["'self'"],
  'style-src': ["'self'", ...UI_STYLE_HASHES],
  'img-src': ["'self'", 'data:', 'blob:'],
  'font-src': ["'self'"],
  'connect-src': ["'none'"],
  'base-uri': ["'none'"],
  'form-action': ["'none'"],
  'object-src': ["'none'"],
};

export function cspFor(mode: CspMode, delivery: CspDelivery): string {
  const directives: Record<string, readonly string[]> = { ...BASE };
  if (mode === 'dev') {
    directives['style-src'] = ["'self'", "'unsafe-inline'"];
    directives['img-src'] = ["'self'", 'data:', 'blob:', 'app://board'];
    directives['connect-src'] = ["'self'", 'ws://localhost:*'];
  }
  if (delivery === 'header') directives['frame-ancestors'] = ["'none'"];
  return Object.entries(directives)
    .map(([name, sources]) => `${name} ${sources.join(' ')}`)
    .join('; ');
}
