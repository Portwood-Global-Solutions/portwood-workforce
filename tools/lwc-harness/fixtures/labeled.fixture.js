import { createElement } from 'lwc';
import PwHarnessLabeled from './pwHarnessLabeled/pwHarnessLabeled';

it('renders a field with a label', () => {
    const element = createElement('pw-harness-labeled', { is: PwHarnessLabeled });
    document.body.appendChild(element);
    expect(element.shadowRoot.querySelector('input')).not.toBeNull();
});
