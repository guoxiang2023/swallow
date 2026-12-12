import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { ISettingsStore } from '../../contracts/ISettingsStore';
import { RecordingOptions } from '../../domain/RecordingOptions';

/**
 * Persists recording defaults. System audio is fixed by the platform and is
 * intentionally not writable here.
 */
export class HarmonySettingsStore implements ISettingsStore {
  private context: common.UIAbilityContext;
  private store: preferences.Preferences | undefined = undefined;

  constructor(context: common.UIAbilityContext) {
    this.context = context;
  }

  async loadRecordingOptions(): Promise<RecordingOptions> {
    const store = await this.getStore();
    const microphone = await store.get('recording.microphone', true);
    return new RecordingOptions(microphone === true, true);
  }

  async saveRecordingOptions(options: RecordingOptions): Promise<void> {
    const store = await this.getStore();
    await store.put('recording.microphone', options.microphone);
    await store.flush();
  }

  private async getStore(): Promise<preferences.Preferences> {
    if (this.store === undefined) {
      this.store = await preferences.getPreferences(this.context, 'swallow_settings');
    }
    return this.store;
  }
}
