import { formBindingData, FormExtensionAbility, formInfo, formProvider } from '@kit.FormKit';
import { Want } from '@kit.AbilityKit';
import { getTodayClassCard, MillisecondsToDate, getExamListCard } from 'core';
import { getCurrentWeekdayText } from '../util/ToolsUtil';

export default class EntryFormAbility extends FormExtensionAbility {
  onAddForm(want: Want) {
    const formID = want.parameters!['ohos.extra.param.key.form_identity'].toString()
    let formName = ''
    if (want.parameters && want.parameters['ohos.extra.param.key.form_name']) {
      formName = want.parameters['ohos.extra.param.key.form_name'].toString()
    }

    if (formName === 'widgetClass') {
      return formBindingData.createFormBindingData({
        formID: formID,
        weekText: getCurrentWeekdayText(this.context),
        todayList: getTodayClassCard(this.context)
      });
    }

    if (formName === 'widgetExam') {
      return formBindingData.createFormBindingData({
        formID: formID,
        dateText: MillisecondsToDate(Date.now()),
        todayList: getExamListCard(this.context)
      });
    }

    return formBindingData.createFormBindingData({
      formID: formID
    });
  }

  onCastToNormalForm(formId: string) {
    // Called when the form provider is notified that a temporary form is successfully
    // converted to a normal form.
  }

  onUpdateForm(formId: string) {
    let formMsg = formBindingData.createFormBindingData({
      autoUpdate: Date.now()
    })
    formProvider.updateForm(formId, formMsg)
  }

  onFormEvent(formId: string, message: string) {
    switch (message){
      case '"updateLesson"':
        formProvider.updateForm(formId, formBindingData.createFormBindingData({
          weekText: getCurrentWeekdayText(this.context),
          todayList: getTodayClassCard(this.context)
        }))
        break
      case '"updateExam"':
        formProvider.updateForm(formId, formBindingData.createFormBindingData({
          dateText: MillisecondsToDate(Date.now()),
          todayList: getExamListCard(this.context)
        }))
    }
  }

  onRemoveForm(formId: string) {
    // Called to notify the form provider that a specified form has been destroyed.
  }

  onAcquireFormState(want: Want) {
    // Called to return a {@link FormState} object.
    return formInfo.FormState.READY;
  }
}
