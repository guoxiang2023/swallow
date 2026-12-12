/**
 * Recording inputs selected before a session starts.
 *
 * HarmonyOS's AVScreenCaptureRecorder always captures system audio. The
 * systemAudio field is kept in the shared options contract and displayed as
 * fixed-on; only microphone capture can be toggled independently.
 */
export class RecordingOptions {
  microphone: boolean;
  systemAudio: boolean;

  constructor(microphone: boolean = true, systemAudio: boolean = true) {
    this.microphone = microphone;
    this.systemAudio = systemAudio;
  }
}
