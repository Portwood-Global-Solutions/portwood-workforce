import { useEffect } from 'react';
import '@/styles/themes.css';

/**
 * Tries a look on one screen only (DES-002): sets data-pw-theme on the html
 * element while the screen is open, so the theme's tokens in themes.css apply
 * to the shell and the page, and puts the old value back on the way out.
 */
export function useScreenTheme(name: string): void {
  useEffect(() => {
    const root = document.documentElement;
    const before = root.dataset.pwTheme;
    root.dataset.pwTheme = name;
    return () => {
      if (before === undefined) delete root.dataset.pwTheme;
      else root.dataset.pwTheme = before;
    };
  }, [name]);
}
