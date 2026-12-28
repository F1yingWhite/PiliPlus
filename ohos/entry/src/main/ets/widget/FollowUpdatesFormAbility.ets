import { Want } from '@kit.AbilityKit';
import { FormExtensionAbility, formBindingData, formInfo } from '@kit.FormKit';
import { FOLLOW_REFRESH_ACTION, FollowUpdatesSnapshot } from './FollowUpdatesData';
import { FollowUpdatesPublisher } from './FollowUpdatesPublisher';

export default class FollowUpdatesFormAbility extends FormExtensionAbility {
  onAddForm(want: Want): formBindingData.FormBindingData {
    const formId: string = String(want.parameters?.[formInfo.FormParam.IDENTITY_KEY] ?? '');
    const snapshot: FollowUpdatesSnapshot = FollowUpdatesPublisher.readSnapshot(this.context);
    if (!snapshot.loggedIn) {
      return FollowUpdatesPublisher.temporaryData('login');
    }
    if (snapshot.items.length === 0) {
      return FollowUpdatesPublisher.temporaryData('empty');
    }
    if (formId.length > 0) {
      this.onUpdateForm(formId);
    }
    return FollowUpdatesPublisher.temporaryData('ready', snapshot.items);
  }

  onCastToNormalForm(formId: string): void {
    this.onUpdateForm(formId);
  }

  onUpdateForm(formId: string): void {
    FollowUpdatesPublisher.refreshFromSnapshot(this.context, [formId]).catch((): void => {});
  }

  onFormEvent(formId: string, message: string): void {
    try {
      const params: Record<string, Object> = JSON.parse(message) as Record<string, Object>;
      if (params?.['action'] === FOLLOW_REFRESH_ACTION) {
        this.onUpdateForm(formId);
      }
    } catch (_) {}
  }
}
