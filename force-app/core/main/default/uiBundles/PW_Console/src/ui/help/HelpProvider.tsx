import {
  createContext,
  useCallback,
  useContext,
  useEffect,
  useMemo,
  useRef,
  useState,
  type ReactNode,
} from 'react';
import type { HelpAdapter, HelpTarget } from './types';

/** What the panel was asked to show: one article, or whatever explains a screen. */
export type HelpRequest = { target: HelpTarget } | { screenKeys: string[] };

export interface HelpApi {
  adapter: HelpAdapter;
  isOpen: boolean;
  request: HelpRequest | null;
  /** Opens the panel at an article step, and remembers where focus was. */
  open: (target: HelpTarget) => void;
  /** Opens the panel at the article that explains this screen (looked up in the help index). */
  openForScreen: (screenKeys: string[]) => void;
  /** Closes the panel and puts focus back where it was. */
  close: () => void;
  /** An article a page names for itself; it wins over the screen lookup. */
  pageTarget: HelpTarget | null;
  setPageTarget: (target: HelpTarget | null) => void;
}

const HelpContext = createContext<HelpApi | null>(null);

export function HelpProvider({
  adapter,
  children,
}: {
  adapter: HelpAdapter;
  children: ReactNode;
}) {
  const [request, setRequest] = useState<HelpRequest | null>(null);
  const [pageTarget, setPageTarget] = useState<HelpTarget | null>(null);
  const returnFocus = useRef<HTMLElement | null>(null);

  const remember = () => {
    const active = document.activeElement;
    if (active instanceof HTMLElement && !active.closest('.pw-help-panel')) {
      returnFocus.current = active;
    }
  };

  const open = useCallback((target: HelpTarget) => {
    remember();
    setRequest({ target });
  }, []);

  const openForScreen = useCallback((screenKeys: string[]) => {
    remember();
    setRequest({ screenKeys });
  }, []);

  const close = useCallback(() => {
    setRequest(null);
    const target = returnFocus.current;
    returnFocus.current = null;
    if (target?.isConnected) setTimeout(() => target.focus(), 0);
  }, []);

  const api = useMemo(
    () => ({
      adapter,
      isOpen: request !== null,
      request,
      open,
      openForScreen,
      close,
      pageTarget,
      setPageTarget,
    }),
    [adapter, request, open, openForScreen, close, pageTarget]
  );
  return <HelpContext.Provider value={api}>{children}</HelpContext.Provider>;
}

export function useHelp(): HelpApi {
  const api = useContext(HelpContext);
  if (!api) throw new Error('useHelp needs a HelpProvider above it.');
  return api;
}

/** Names the how-to article for the page on screen, for the shell's Help button. */
export function usePageHelp(slug: string, step?: number) {
  const { setPageTarget } = useHelp();
  useEffect(() => {
    setPageTarget({ slug, step });
    return () => setPageTarget(null);
  }, [setPageTarget, slug, step]);
}
