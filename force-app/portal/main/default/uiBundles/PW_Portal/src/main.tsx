import { StrictMode } from 'react';
import { createRoot } from 'react-dom/client';
import { createFetchTransport, type PwTransport } from '@/api/generated';
import { detectLocale } from '@/i18n';
import { App } from './App';
import './styles/tokens.css';
import './styles/theme.css';
import '@/ui/base.css';
import '@/ui/ui.css';
import '@/wizard/wizard.css';
import './styles.css';

/**
 * In the org the portal calls its Apex REST resources. The dev server answers
 * from the generated fixtures instead (the build drops this branch).
 */
async function pickTransport(): Promise<PwTransport> {
  if (import.meta.env.PROD) return createFetchTransport();
  const { createMockTransport } = await import('@/api/mocks');
  return createMockTransport({ session: () => null });
}

const root = document.getElementById('root');
if (root) {
  void pickTransport().then(transport => {
    createRoot(root).render(
      <StrictMode>
        <App locale={detectLocale()} transport={transport} />
      </StrictMode>
    );
  });
}
