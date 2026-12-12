/**
 * Converts AVRecorder's PCM max amplitude into a clamped decibel value.
 * 32767 is full scale for the 16-bit mono samples exposed by the platform;
 * -60 dB is the visual floor used by the recording meter.
 */
export class AudioLevel {
  static readonly floorDb: number = -60;

  static toDecibels(amplitude: number): number {
    if (amplitude <= 0) {
      return AudioLevel.floorDb;
    }

    const normalized = Math.min(1, amplitude / 32767);
    const db = 20 * Math.log10(normalized);
    return Math.max(AudioLevel.floorDb, Math.min(0, db));
  }

  static toMeter(db: number): number {
    return Math.max(0, Math.min(1, (db - AudioLevel.floorDb) / -AudioLevel.floorDb));
  }
}
