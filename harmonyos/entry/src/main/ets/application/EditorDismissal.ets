/**
 * Guards one editor route against repeated pops and releases the capture only
 * after in-flight clipboard/save work has stopped using it.
 */
export class EditorDismissal {
  private dismissed: boolean = false;
  private busy: boolean = false;
  private releasePending: boolean = false;
  private onRelease: () => void;

  constructor(onRelease: () => void) {
    this.onRelease = onRelease;
  }

  begin(): void {
    this.busy = true;
  }

  isDismissed(): boolean {
    return this.dismissed;
  }

  /** Returns true only for the first dismissal of this editor. */
  dismiss(): boolean {
    if (this.dismissed) {
      return false;
    }
    this.dismissed = true;
    this.releaseWhenIdle();
    return true;
  }

  finish(): void {
    this.busy = false;
    if (this.releasePending) {
      this.releasePending = false;
      this.onRelease();
    }
  }

  private releaseWhenIdle(): void {
    if (this.busy) {
      this.releasePending = true;
      return;
    }
    this.onRelease();
  }
}
