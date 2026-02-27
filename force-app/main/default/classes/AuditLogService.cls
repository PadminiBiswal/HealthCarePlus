/**
 * @description Service class for creating audit log records
 * Tracks all changes to Patient__c fields for compliance and reporting
 * 
 * FEATURES:
 * - Tracks all field changes (not just sensitive fields)
 * - Bulk-safe (handles 200 records)
 * - Captures: field name, old value, new value, user, timestamp
 * - Excludes system fields (LastModifiedDate, SystemModstamp, etc.)
 */
public class AuditLogService {
    
    // Fields to exclude from audit logging (system fields)
    private static final Set<String> EXCLUDED_FIELDS = new Set<String>{
        'Id', 'CreatedDate', 'CreatedById', 'LastModifiedDate', 
        'LastModifiedById', 'SystemModstamp', 'LastViewedDate', 
        'LastReferencedDate', 'LastActivityDate', 'Last_EHR_Sync__c'
    };
    
    // Sensitive fields that need special attention
    private static final Set<String> SENSITIVE_FIELDS = new Set<String>{
        'SSN__c', 'Medical_Record_Number__c', 'Date_of_Birth__c'
    };
    
    /**
     * @description Create audit log records for all changed fields
     * @param oldMap - Trigger.oldMap
     * @param newMap - Trigger.newMap
     */
    public static void createAuditLogs(Map<Id, Patient__c> oldMap, Map<Id, Patient__c> newMap) {
        // Check if audit logging is enabled
        if(!TriggerSettings.isAuditLoggingEnabled()) {
            System.debug('Audit logging is disabled via custom settings');
            return;
        }
        
        List<Audit_Log__c> auditLogs = new List<Audit_Log__c>();
        
        // Get all field names from Patient object
        Map<String, Schema.SObjectField> fieldMap = Schema.SObjectType.Patient__c.fields.getMap();
        
        // Loop through each patient
        for(Id patientId : newMap.keySet()) {
            Patient__c oldPatient = oldMap.get(patientId);
            Patient__c newPatient = newMap.get(patientId);
            
            // Check each field for changes
            for(String fieldName : fieldMap.keySet()) {
                // Skip excluded fields
                if(EXCLUDED_FIELDS.contains(fieldName)) {
                    continue;
                }
                
                // Get old and new values
                Object oldValue = oldPatient.get(fieldName);
                Object newValue = newPatient.get(fieldName);
                
                // Check if value changed
                if(hasValueChanged(oldValue, newValue)) {
                    Audit_Log__c log = new Audit_Log__c(
                        Patient__c = patientId,
                        Field_Changed__c = fieldName,
                        Old_Value__c = truncateValue(oldValue),
                        New_Value__c = truncateValue(newValue),
                        Changed_By__c = UserInfo.getUserId(),
                        Changed_Date__c = System.now(),
                        Change_Type__c = 'Update',
                        Access_Level__c = SENSITIVE_FIELDS.contains(fieldName) ? 'Restricted' : 'Standard'
                    );
                    auditLogs.add(log);
                }
            }
        }
        
        // Insert audit logs
        if(!auditLogs.isEmpty()) {
            try {
                insert auditLogs;
                System.debug('Created ' + auditLogs.size() + ' audit log records');
            } catch(Exception e) {
                System.debug('Error creating audit logs: ' + e.getMessage());
                // Don't throw exception - audit logging shouldn't block main transaction
            }
        }
    }
    
    /**
     * @description Create audit log for patient insert
     * @param newPatients - List of newly inserted patients
     */
    public static void createInsertAuditLogs(List<Patient__c> newPatients) {
        if(!TriggerSettings.isAuditLoggingEnabled()) {
            return;
        }
        
        List<Audit_Log__c> auditLogs = new List<Audit_Log__c>();
        
        for(Patient__c patient : newPatients) {
            Audit_Log__c log = new Audit_Log__c(
                Patient__c = patient.Id,
                Field_Changed__c = 'Record Created',
                New_Value__c = 'Patient record created: ' + patient.First_Name__c + ' ' + patient.Last_Name__c,
                Changed_By__c = UserInfo.getUserId(),
                Changed_Date__c = System.now(),
                Change_Type__c = 'Create',
                Access_Level__c = 'Standard'
            );
            auditLogs.add(log);
        }
        
        if(!auditLogs.isEmpty()) {
            try {
                insert auditLogs;
                System.debug('Created ' + auditLogs.size() + ' insert audit log records');
            } catch(Exception e) {
                System.debug('Error creating insert audit logs: ' + e.getMessage());
            }
        }
    }
    
    /**
     * @description Create audit log for sensitive field access
     * @param patientId - Patient being accessed
     * @param fieldName - Field being accessed
     * @param reason - Reason for access
     */
    public static void logSensitiveFieldAccess(Id patientId, String fieldName, String reason) {
        if(!TriggerSettings.isAuditLoggingEnabled()) {
            return;
        }
        
        try {
            Audit_Log__c log = new Audit_Log__c(
                Patient__c = patientId,
                Field_Changed__c = fieldName,
                Changed_By__c = UserInfo.getUserId(),
                Changed_Date__c = System.now(),
                Change_Type__c = 'Access',
                Access_Level__c = 'Restricted',
                Access_Reason__c = reason
            );
            insert log;
            System.debug('Logged sensitive field access: ' + fieldName);
        } catch(Exception e) {
            System.debug('Error logging sensitive field access: ' + e.getMessage());
        }
    }
    
    // ========== HELPER METHODS ==========
    
    /**
     * @description Check if value has changed (handles nulls)
     * @param oldValue - Old field value
     * @param newValue - New field value
     * @return Boolean - True if changed
     */
    private static Boolean hasValueChanged(Object oldValue, Object newValue) {
        // Both null - no change
        if(oldValue == null && newValue == null) {
            return false;
        }
        
        // One is null - changed
        if(oldValue == null || newValue == null) {
            return true;
        }
        
        // Compare values
        return String.valueOf(oldValue) != String.valueOf(newValue);
    }
    
    /**
     * @description Truncate value to fit in field (255 char limit)
     * @param value - Value to truncate
     * @return String - Truncated value
     */
    private static String truncateValue(Object value) {
        if(value == null) {
            return null;
        }
        
        String strValue = String.valueOf(value);
        return strValue.length() > 255 ? strValue.substring(0, 252) + '...' : strValue;
    }
}