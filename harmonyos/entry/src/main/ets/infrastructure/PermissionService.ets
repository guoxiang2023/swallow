import { abilityAccessCtrl, common, Permissions } from '@kit.AbilityKit';
import { IPermissionService } from '../contracts/IPermissionService';

export class HarmonyPermissionService implements IPermissionService {
  private context: common.UIAbilityContext;

  constructor(context: common.UIAbilityContext) {
    this.context = context;
  }

  async requestMicrophone(): Promise<boolean> {
    const manager = abilityAccessCtrl.createAtManager();
    const permissions: Permissions[] = ['ohos.permission.MICROPHONE'];
    const result = await manager.requestPermissionsFromUser(this.context, permissions);
    return result.authResults.length > 0 && result.authResults[0] === 0;
  }
}
