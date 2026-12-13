import { StrictMode } from 'react';
import { createRoot } from 'react-dom/client';
import { detectLocale } from '@/i18n';
import {
  createConsoleHelpAdapter,
  createConsoleWizardAdapters,
} from '@/console/services';
import { ConsoleApp } from './ConsoleApp';
import './styles/tokens.css';
import './ui/base.css';
import './ui/ui.css';
import './wizard/wizard.css';

const root = document.getElementById('root');
if (root) {
  createRoot(root).render(
    <StrictMode>
      <ConsoleApp
        locale={detectLocale()}
        helpAdapter={createConsoleHelpAdapter()}
        wizardAdapters={createConsoleWizardAdapters()}
      />
    </StrictMode>
  );
}
