import { render, screen } from '@testing-library/react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { expectNoAxeViolations } from '@/test/axe';
import { registrationFixtures, shiftFixtures } from '@/test/fixtures';
import { QrCode, scanQr, type QrFrame } from '.';

type Point = [number, number];

/** The ticket codes in the shared fixtures. */
const FIXTURE_CODES = [...registrationFixtures, ...shiftFixtures]
  .map(record => record.PW_Check_In_Ref__c)
  .filter((code): code is string => Boolean(code));

/** The first fixture ticket code. */
const FIRST_CODE = FIXTURE_CODES[0] ?? '';

/** 200 ticket codes shaped like the fixtures' (a fixture code's start and a number). */
const TICKET_CODES = Array.from(
  { length: 200 },
  (_, index) =>
    `${(FIXTURE_CODES[index % FIXTURE_CODES.length] ?? '').slice(0, 6)}${String(index).padStart(4, '0')}`
);

/** The closed outlines of an SVG path made only of M, L, and Z commands. */
function outlines(d: string): Point[][] {
  const shapes: Point[][] = [];
  for (const [, command, x, y] of d.matchAll(
    /([MLZ])(?:(-?[\d.]+) (-?[\d.]+))?/g
  )) {
    if (command === 'M') shapes.push([[Number(x), Number(y)]]);
    if (command === 'L') shapes.at(-1)?.push([Number(x), Number(y)]);
  }
  return shapes;
}

/** Whether SVG's default nonzero fill rule fills a point. */
function filled(shapes: Point[][], x: number, y: number): boolean {
  let winding = 0;
  for (const shape of shapes) {
    shape.forEach(([ax, ay], index) => {
      const [bx, by] = shape[(index + 1) % shape.length] ?? [ax, ay];
      const side = (bx - ax) * (y - ay) - (x - ax) * (by - ay);
      if (ay <= y && by > y && side > 0) winding += 1;
      if (by <= y && ay > y && side < 0) winding -= 1;
    });
  }
  return winding !== 0;
}

/** Paints the drawn code the way a camera sees it: 4 pixels a module, dark on light. */
function photograph(svg: Element, scale = 4): QrFrame {
  const [left = 0, top = 0, size = 0] = (svg.getAttribute('viewBox') ?? '')
    .split(' ')
    .map(Number);
  const shapes = outlines(svg.querySelector('path')?.getAttribute('d') ?? '');
  const width = size * scale;
  const data = new Uint8ClampedArray(width * width * 4).fill(255);
  for (let row = 0; row < size; row++) {
    for (let column = 0; column < size; column++) {
      if (!filled(shapes, left + column + 0.5, top + row + 0.5)) continue;
      for (let dy = 0; dy < scale; dy++) {
        const start = ((row * scale + dy) * width + column * scale) * 4;
        for (let pixel = start; pixel < start + scale * 4; pixel += 4) {
          data.fill(0, pixel, pixel + 3);
        }
      }
    }
  }
  return { data, width, height: width };
}

afterEach(() => {
  vi.unstubAllGlobals();
});

describe('QrCode', () => {
  it('draws a code that scanQr reads back, for 200 ticket codes', async () => {
    expect(FIXTURE_CODES.length).toBeGreaterThan(0);
    for (const code of TICKET_CODES) {
      const { container, unmount } = render(
        <QrCode value={code} label={`Ticket ${code}`} />
      );
      const svg = container.querySelector('svg');
      expect(svg).not.toBeNull();
      await expect(scanQr(photograph(svg as Element))).resolves.toBe(code);
      unmount();
    }
  });

  it('reads back the ticket code from the scenario', async () => {
    const { container } = render(<QrCode value="K7Q2M9XP" label="Ticket" />);
    const svg = container.querySelector('svg') as Element;
    await expect(scanQr(photograph(svg))).resolves.toBe('K7Q2M9XP');
  });

  it('has an accessible name and shows the code as text beside it', async () => {
    const { container } = render(
      <QrCode value={FIRST_CODE} label="Ticket code for Ava Reed" size={120} />
    );
    const image = screen.getByRole('img', { name: 'Ticket code for Ava Reed' });
    expect(image).toHaveAttribute('width', '120');
    expect(screen.getByText(FIRST_CODE)).toBeVisible();
    expect(container.querySelector('figcaption')).toHaveTextContent(FIRST_CODE);
    await expectNoAxeViolations(container);
  });

  it('renders 200 ticket codes on one page quickly', () => {
    const started = performance.now();
    render(
      <ul>
        {TICKET_CODES.map(code => (
          <li key={code}>
            <QrCode value={code} label={`Ticket ${code}`} size={96} />
          </li>
        ))}
      </ul>
    );
    expect(performance.now() - started).toBeLessThan(3000);
    expect(screen.getAllByRole('img')).toHaveLength(200);
  });
});

describe('scanQr', () => {
  const blank: QrFrame = {
    data: new Uint8ClampedArray(64 * 64 * 4).fill(255),
    width: 64,
    height: 64,
  };

  it('answers null when the frame shows no code', async () => {
    await expect(scanQr(blank)).resolves.toBeNull();
  });

  it("uses the browser's reader when it reads QR codes", async () => {
    const detect = vi.fn().mockResolvedValue([{ rawValue: 'PCG62759' }]);
    vi.stubGlobal(
      'BarcodeDetector',
      class {
        static getSupportedFormats = () => Promise.resolve(['qr_code']);
        detect = detect;
      }
    );
    await expect(scanQr(blank)).resolves.toBe('PCG62759');
    expect(detect).toHaveBeenCalledWith(blank);
  });

  it("answers null when the browser's reader sees no code", async () => {
    vi.stubGlobal(
      'BarcodeDetector',
      class {
        detect = () => Promise.resolve([]);
      }
    );
    await expect(scanQr(blank)).resolves.toBeNull();
  });

  it('falls back to the bundled decoder when the browser cannot read QR codes', async () => {
    const detect = vi.fn();
    vi.stubGlobal(
      'BarcodeDetector',
      class {
        static getSupportedFormats = () => Promise.resolve(['ean_13']);
        detect = detect;
      }
    );
    const { container } = render(<QrCode value="RGQYQTT2" label="Ticket" />);
    const frame = photograph(container.querySelector('svg') as Element);
    await expect(scanQr(frame)).resolves.toBe('RGQYQTT2');
    expect(detect).not.toHaveBeenCalled();
  });

  it("falls back to the bundled decoder when the browser's reader fails", async () => {
    vi.stubGlobal(
      'BarcodeDetector',
      class {
        detect = () => Promise.reject(new Error('not allowed'));
      }
    );
    const { container } = render(<QrCode value="KDGS6JVC" label="Ticket" />);
    const frame = photograph(container.querySelector('svg') as Element);
    await expect(scanQr(frame)).resolves.toBe('KDGS6JVC');
  });
});
