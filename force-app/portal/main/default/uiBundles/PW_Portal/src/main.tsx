import { StrictMode } from 'react';
import { createRoot } from 'react-dom/client';
import { detectLocale } from '@/i18n';
import { App } from './App';
import './styles/tokens.css';
import './styles/theme.css';
import '@/ui/base.css';
import '@/ui/ui.css';
import '@/wizard/wizard.css';
import './styles.css';

const root = document.getElementById('root');
if (root) {
  createRoot(root).render(
    <StrictMode>
      <App locale={detectLocale()} />
    </StrictMode>
  );
}
