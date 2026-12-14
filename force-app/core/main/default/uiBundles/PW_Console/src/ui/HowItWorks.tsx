import { useId } from 'react';

export interface HowItWorksProps {
  /** Such as "How Today works". */
  title: string;
  /** Two to four short steps, in order, each one plain sentence. */
  steps: string[];
}

/**
 * In-page help: the few things you do on this screen, numbered, in a quiet
 * band under the intro. The Help button opens the full article.
 */
export function HowItWorks({ title, steps }: HowItWorksProps) {
  const headingId = useId();
  return (
    <section className="pw-how" aria-labelledby={headingId}>
      <h2 id={headingId} className="pw-how__title">
        {title}
      </h2>
      <ol className="pw-how__steps">
        {steps.map(step => (
          <li key={step}>{step}</li>
        ))}
      </ol>
    </section>
  );
}
