import {
  forwardRef,
  useEffect,
  useId,
  useImperativeHandle,
  useRef,
  useState,
  type PointerEvent,
} from 'react';
import { useI18n } from '@/i18n';
import { Button } from '@/ui';

/** The drawing box's height in pixels; its width follows the column. */
const PAD_HEIGHT = 160;

/** What the page reads from the pad when it signs. */
export interface SignaturePadHandle {
  /** The drawn mark as a PNG data URL, or null when nothing is drawn. */
  toDataUrl(): string | null;
  clear(): void;
}

/**
 * A box to draw a signature with a finger, pen, or mouse. Optional: the typed
 * name is the signature, so a keyboard user never needs the pad.
 */
export const SignaturePad = forwardRef<SignaturePadHandle>(
  function SignaturePad(_props, ref) {
    const { t } = useI18n();
    const id = useId();
    const canvas = useRef<HTMLCanvasElement>(null);
    const surface = useRef<HTMLDivElement>(null);
    const drawing = useRef(false);
    const [drawn, setDrawn] = useState(false);

    // Match the drawing surface to the box's size on screen, so lines land
    // under the finger on a phone and on a wide screen alike.
    useEffect(() => {
      const box = canvas.current;
      const room = surface.current?.clientWidth ?? 0;
      // The box fills the column; the 2 px are its border.
      if (box && room > 2) box.width = room - 2;
    }, []);

    const context = () => {
      try {
        return canvas.current?.getContext('2d') ?? null;
      } catch {
        return null;
      }
    };

    const point = (event: PointerEvent<HTMLCanvasElement>) => {
      const rect = event.currentTarget.getBoundingClientRect();
      return { x: event.clientX - rect.left, y: event.clientY - rect.top };
    };

    const start = (event: PointerEvent<HTMLCanvasElement>) => {
      const pen = context();
      if (!pen) return;
      event.currentTarget.setPointerCapture?.(event.pointerId);
      drawing.current = true;
      const { x, y } = point(event);
      pen.lineWidth = 2.5;
      pen.lineCap = 'round';
      pen.lineJoin = 'round';
      pen.strokeStyle = getComputedStyle(event.currentTarget).color;
      pen.beginPath();
      pen.moveTo(x, y);
    };

    const move = (event: PointerEvent<HTMLCanvasElement>) => {
      if (!drawing.current) return;
      const pen = context();
      if (!pen) return;
      const { x, y } = point(event);
      pen.lineTo(x, y);
      pen.stroke();
      setDrawn(true);
    };

    const stop = () => {
      drawing.current = false;
    };

    const clear = () => {
      const box = canvas.current;
      context()?.clearRect(0, 0, box?.width ?? 0, box?.height ?? 0);
      setDrawn(false);
    };

    useImperativeHandle(ref, () => ({
      toDataUrl() {
        if (!drawn || !canvas.current) return null;
        try {
          return canvas.current.toDataURL('image/png');
        } catch {
          return null;
        }
      },
      clear,
    }));

    return (
      <div
        className="pw-field pw-sign-waivers__pad"
        role="group"
        aria-labelledby={`${id}-label`}
        aria-describedby={`${id}-hint`}
      >
        <p className="pw-field__label" id={`${id}-label`}>
          {t('signWaivers.sign.draw')} {t('common.field.optional')}
        </p>
        <p className="pw-field__hint" id={`${id}-hint`}>
          {t('signWaivers.sign.drawHint')}
        </p>
        <div ref={surface} className="pw-sign-waivers__surface">
          <canvas
            ref={canvas}
            className="pw-sign-waivers__canvas"
            height={PAD_HEIGHT}
            onPointerDown={start}
            onPointerMove={move}
            onPointerUp={stop}
            onPointerLeave={stop}
            onPointerCancel={stop}
          />
        </div>
        <div>
          <Button
            icon="retry"
            label={t('signWaivers.sign.clear')}
            disabled={!drawn}
            onClick={clear}
          />
        </div>
      </div>
    );
  }
);
