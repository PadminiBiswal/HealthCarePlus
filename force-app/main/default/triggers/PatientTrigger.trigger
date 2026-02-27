/**
 * @description Single trigger for Patient__c object
 * Uses trigger handler pattern - ALL logic is in handler classes
 * 
 * BEST PRACTICE: Only ONE trigger per object
 * This trigger just instantiates the handler and calls run()
 */

 trigger PatientTrigger on Patient__c (
    before insert,
    before update,
    after insert,
    after update
) {
    new PatientTriggerHandler().run();
}
