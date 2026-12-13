import { forwardRef, type HTMLAttributes } from 'react';

export type HeadingLevel = 1 | 2 | 3 | 4;

export interface HeadingProps extends HTMLAttributes<HTMLHeadingElement> {
  level: HeadingLevel;
}

/** A heading whose level follows the page outline, not its looks. */
export const Heading = forwardRef<HTMLHeadingElement, HeadingProps>(
  function Heading({ level, ...rest }, ref) {
    const Tag = `h${level}` as const;
    return <Tag ref={ref} {...rest} />;
  }
);
