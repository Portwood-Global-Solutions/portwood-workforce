import jsQR from 'jsqr';

/** One camera frame, as a canvas gives it (ImageData). */
export type QrFrame = Pick<ImageData, 'data' | 'width' | 'height'>;

interface DetectedBarcode {
  rawValue: string;
}

interface BarcodeDetectorLike {
  detect(source: QrFrame): Promise<DetectedBarcode[]>;
}

interface BarcodeDetectorClass {
  new (options: { formats: string[] }): BarcodeDetectorLike;
  getSupportedFormats?(): Promise<string[]>;
}

const QR_FORMAT = 'qr_code';

/** The browser's own barcode reader, when it has one that reads QR codes. */
async function browserDetector(): Promise<BarcodeDetectorLike | null> {
  const Detector = (globalThis as { BarcodeDetector?: BarcodeDetectorClass })
    .BarcodeDetector;
  if (!Detector) return null;
  const formats = (await Detector.getSupportedFormats?.()) ?? [QR_FORMAT];
  return formats.includes(QR_FORMAT)
    ? new Detector({ formats: [QR_FORMAT] })
    : null;
}

/**
 * Reads the QR code in a camera frame. Uses the browser's BarcodeDetector when it reads QR
 * codes, and the bundled decoder otherwise (or when the browser's reader fails).
 * @returns the text the code holds, or null when the frame shows no readable code
 */
export async function scanQr(frame: QrFrame): Promise<string | null> {
  try {
    const detector = await browserDetector();
    if (detector) {
      const found = await detector.detect(frame);
      return found[0]?.rawValue ?? null;
    }
  } catch {
    // The browser's reader is missing a piece or refused the frame; the bundled decoder reads it.
  }
  const code = jsQR(frame.data, frame.width, frame.height, {
    inversionAttempts: 'dontInvert',
  });
  return code?.data ?? null;
}
