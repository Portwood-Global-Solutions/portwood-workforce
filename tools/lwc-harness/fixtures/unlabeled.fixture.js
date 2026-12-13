import { createElement } from 'lwc';
import PwHarnessUnlabeled from './pwHarnessUnlabeled/pwHarnessUnlabeled';

// Passes its own assertion; the axe rules after the test must fail it for the missing label.
it('renders a field with no label', () => {
    const element = createElement('pw-harness-unlabeled', { is: PwHarnessUnlabeled });
    document.body.appendChild(element);
    expect(element.shadowRoot.querySelector('input')).not.toBeNull();
});
