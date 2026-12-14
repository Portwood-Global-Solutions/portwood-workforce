import { useMemo } from 'react';
import { correction, generate } from 'lean-qr';
import { toSvgPath } from 'lean-qr/extras/svg';
import { cx } from '../cx';
import './qr.css';

/** The light border every QR code needs around it, in modules. */
export const QUIET_ZONE = 4;

export interface QrCodeProps {
  /** The text the code holds, such as a ticket code. It also shows as text under the code. */
  value: string;
  /** What the code is, read by screen readers, such as "Ticket code for Ava Reed". */
  label: string;
  /** Width and height on screen, in pixels. */
  size?: number;
  className?: string;
}

/** The outline of a QR code's dark modules, for an SVG path, and its width in modules. */
export function qrOutline(value: string): { path: string; modules: number } {
  const code = generate(value, { minCorrectionLevel: correction.M });
  return { path: toSvgPath(code), modules: code.size };
}

/**
 * A QR code drawn as an SVG, with its text beside it for people who cannot scan.
 * The library is bundled; nothing is fetched from another site.
 */
export function QrCode({ value, label, size = 192, className }: QrCodeProps) {
  const { path, modules } = useMemo(() => qrOutline(value), [value]);
  const box = modules + QUIET_ZONE * 2;
  return (
    <figure className={cx('pw-qr', className)}>
      <svg
        className="pw-qr__code"
        role="img"
        aria-label={label}
        viewBox={`${-QUIET_ZONE} ${-QUIET_ZONE} ${box} ${box}`}
        width={size}
        height={size}
        shapeRendering="crispEdges"
      >
        <rect
          className="pw-qr__light"
          x={-QUIET_ZONE}
          y={-QUIET_ZONE}
          width={box}
          height={box}
        />
        <path className="pw-qr__dark" d={path} />
      </svg>
      <figcaption className="pw-qr__text">{value}</figcaption>
    </figure>
  );
}
