// QR codes for tickets and check-in (PLT-006). The Console imports '@/ui/qr'; so does the portal,
// through its @/ui alias. lean-qr draws and jsQR reads; both are bundled, never fetched.
export { QrCode, QUIET_ZONE, qrOutline } from './QrCode';
export type { QrCodeProps } from './QrCode';
export { scanQr } from './scanQr';
export type { QrFrame } from './scanQr';
