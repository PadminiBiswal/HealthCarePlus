/**
 * @description Trigger handler for Patient__c object
 * Extends TriggerHandler base class and routes to PatientTriggerHelper
 * 
 * RESPONSIBILITY: Route trigger events to appropriate helper methods
 * DOES NOT contain business logic - only routing
 */
public class PatientTriggerHandler extends TriggerHandler {
    
    /**
     * @description After Insert context
     * Handles: Audit logging
     */
    protected override void afterInsert() {
        if(!TriggerSettings.isPatientTriggerEnabled()) {
            return;
        }
        
        System.debug('PatientTriggerHandler.afterInsert: Processing ' + this.triggerNew.size() + ' records');
        
        List<Patient__c> newPatients = (List<Patient__c>) this.triggerNew;
        PatientTriggerHelper.handleAfterInsert(newPatients);
    }

    /**
     * @description Before Insert context
     * Validates: HIPAA access, emergency contact
     */
    protected override void beforeInsert() {
        // Check if trigger is enabled via custom settings
        if(!TriggerSettings.isPatientTriggerEnabled()) {
            System.debug('Patient trigger is disabled via custom settings');
            return;
        }
        
        System.debug('PatientTriggerHandler.beforeInsert: Processing ' + this.triggerNew.size() + ' records');
        
        // Cast to Patient__c list
        List<Patient__c> newPatients = (List<Patient__c>) this.triggerNew;
        
        // Route to helper
        PatientTriggerHelper.handleBeforeInsert(newPatients);
    }
    
    /**
     * @description Before Update context
     * Validates: HIPAA access, status transitions, emergency contact
     */
    protected override void beforeUpdate() {
        // Check if trigger is enabled
        if(!TriggerSettings.isPatientTriggerEnabled()) {
            System.debug('Patient trigger is disabled via custom settings');
            return;
        }
        
        System.debug('PatientTriggerHandler.beforeUpdate: Processing ' + this.triggerNew.size() + ' records');
        
        // Cast to Patient__c
        List<Patient__c> newPatients = (List<Patient__c>) this.triggerNew;
        Map<Id, Patient__c> oldMap = (Map<Id, Patient__c>) this.triggerOldMap;
        
        // Route to helper
        PatientTriggerHelper.handleBeforeUpdate(oldMap, newPatients);
    }
    
    /**
     * @description After Update context
     * Handles: Notifications, appointment cancellations, EHR sync
     */
    protected override void afterUpdate() {
        // Check if trigger is enabled
        if(!TriggerSettings.isPatientTriggerEnabled()) {
            System.debug('Patient trigger is disabled via custom settings');
            return;
        }
        
        System.debug('PatientTriggerHandler.afterUpdate: Processing ' + this.triggerNew.size() + ' records');
        
        // Cast to Patient__c
        List<Patient__c> newPatients = (List<Patient__c>) this.triggerNew;
        Map<Id, Patient__c> oldMap = (Map<Id, Patient__c>) this.triggerOldMap;
        
        // Route to helper
        PatientTriggerHelper.handleAfterUpdate(oldMap, newPatients);
    }
}