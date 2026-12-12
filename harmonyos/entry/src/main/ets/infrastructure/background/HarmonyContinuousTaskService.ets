import { common, wantAgent, WantAgent } from '@kit.AbilityKit';
import { backgroundTaskManager } from '@kit.BackgroundTasksKit';
import { IRecordingBackgroundTask } from '../../contracts/IRecordingBackgroundTask';

/**
 * Continuous task adapter for recording. HarmonyOS keeps an audio-recording
 * continuous task alive when the ability moves to the background and shows
 * the system notification entry point.
 */
export class HarmonyContinuousTaskService implements IRecordingBackgroundTask {
  private context: common.UIAbilityContext;
  private active: boolean = false;

  constructor(context: common.UIAbilityContext) {
    this.context = context;
  }

  async start(): Promise<void> {
    if (this.active) {
      return;
    }

    const info: wantAgent.WantAgentInfo = {
      wants: [
        {
          bundleName: this.context.abilityInfo.bundleName,
          abilityName: this.context.abilityInfo.name
        }
      ],
      actionType: wantAgent.OperationType.START_ABILITY,
      requestCode: 0,
      wantAgentFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG]
    };
    const agent: WantAgent = await wantAgent.getWantAgent(info);
    await backgroundTaskManager.startBackgroundRunning(this.context,
      backgroundTaskManager.BackgroundMode.AUDIO_RECORDING, agent);
    this.active = true;
  }

  async stop(): Promise<void> {
    if (!this.active) {
      return;
    }

    this.active = false;
    try {
      await backgroundTaskManager.stopBackgroundRunning(this.context);
    } catch (error) {
      // The system can already have stopped the task when the ability exits.
    }
  }
}
