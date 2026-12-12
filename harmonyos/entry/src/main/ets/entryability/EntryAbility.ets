import { AbilityConstant, UIAbility, Want } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { AppContainer } from '../composition/AppContainer';

export default class EntryAbility extends UIAbility {
  onCreate(_want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    AppContainer.initialize(this.context);
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    windowStage.loadContent('pages/Index', (error) => {
      if (error.code !== 0) {
        console.error('Failed to load Swallow main page: ' + error.message);
      }
    });
  }

  onWindowStageDestroy(): void {
    // Window resources are owned by the stage.
  }

  onDestroy(): void {
    try {
      void AppContainer.get().dispose();
    } catch (error) {
      // The ability can be destroyed before the container was initialized.
    }
  }
}
