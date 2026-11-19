import { createRequire } from 'node:module';
import { describe, expect, it } from 'vitest';

const require = createRequire(import.meta.url);
const radix = createRequire(require.resolve('radix-ui'));

describe('Radix shared overlay state', () => {
  it('Dialog, Popover and Tooltip share one layer and focus registry', () => {
    for (const component of ['dialog', 'popover', 'tooltip']) {
      const componentRequire = createRequire(radix.resolve(`@radix-ui/react-${component}`));
      expect(componentRequire.resolve('@radix-ui/react-dismissable-layer')).toBe(
        radix.resolve('@radix-ui/react-dismissable-layer'),
      );
      if (component !== 'tooltip') {
        expect(componentRequire.resolve('@radix-ui/react-focus-scope')).toBe(
          require.resolve('@radix-ui/react-focus-scope'),
        );
      }
    }
  });
});
