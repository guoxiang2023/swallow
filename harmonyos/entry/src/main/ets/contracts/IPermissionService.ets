export interface IPermissionService {
  requestMicrophone(): Promise<boolean>;
}
