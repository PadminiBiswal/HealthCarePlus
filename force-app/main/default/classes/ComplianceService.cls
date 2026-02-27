/**
 * @description Service class for HIPAA compliance and violation management
 * Centralizes permission checking and violation creation
 * 
 * FEATURES:
 * - Check HIPAA permissions
 * - Create compliance violations
 * - Validate sensitive field access requests
 * - Track access patterns
 */
public class ComplianceService {
    
    // Cache permission set assignments to avoid repeated queries
    private static Map<Id, Set<String>> userPermissionCache = new Map<Id, Set<String>>();
    // Buffer violation records created during trigger processing so they can be inserted
    // after we finish mutating Trigger.new (to ensure changes persist and violations are saved).
    private static List<Compliance_Violation__c> violationBuffer = new List<Compliance_Violation__c>();
    
    /**
     * @description Check if user has HIPAA Administrator permission
     * @param userId - User to check (default: current user)
     * @return Boolean - True if user has permission
     */
    public static Boolean hasHIPAAPermission(Id userId) {
        if(userId == null) {
            userId = UserInfo.getUserId();
        }
        
        // Check cache first
        if(!userPermissionCache.containsKey(userId)) {
            loadUserPermissions(userId);
        }
        
        Set<String> permissions = userPermissionCache.get(userId);
        return permissions != null && permissions.contains('HIPAA_Administrator');
    }
    
    /**
     * @description Check if user has Compliance Officer permission
     * @param userId - User to check
     * @return Boolean - True if user has permission
     */
    public static Boolean hasComplianceOfficerPermission(Id userId) {
        if(userId == null) {
            userId = UserInfo.getUserId();
        }
        
        if(!userPermissionCache.containsKey(userId)) {
            loadUserPermissions(userId);
        }
        
        Set<String> permissions = userPermissionCache.get(userId);
        return permissions != null && permissions.contains('Compliance_Officer');
    }
    
    /**
     * @description Load user's permission sets into cache
     * @param userId - User to load permissions for
     */
    private static void loadUserPermissions(Id userId) {
        Set<String> permissions = new Set<String>();
        
        for(PermissionSetAssignment psa : [
            SELECT PermissionSet.Name
            FROM PermissionSetAssignment
            WHERE AssigneeId = :userId
            AND PermissionSet.Name IN ('HIPAA_Administrator', 'Compliance_Officer')
        ]) {
            permissions.add(psa.PermissionSet.Name);
        }
        
        userPermissionCache.put(userId, permissions);
        System.debug('Loaded permissions for user ' + userId + ': ' + permissions);
    }
    
    /**
     * @description Create a compliance violation record
     * @param patientId - Patient involved (optional)
     * @param violationType - Type of violation
     * @param description - Description of what happened
     * @param severity - Severity level (Low, Medium, High, Critical)
     * @return Id - Created violation record ID
     */
    public static Id createViolation(Id patientId, String violationType, String description, String severity) {
        // Check if compliance monitoring is enabled
        if(!TriggerSettings.isComplianceMonitoringEnabled()) {
            System.debug('Compliance monitoring is disabled, skipping violation creation');
            return null;
        }
        
        try {
            Compliance_Violation__c violation = new Compliance_Violation__c(
                Patient__c = patientId,
                Violation_Type__c = violationType,
                Description__c = description,
                User__c = UserInfo.getUserId(),
                Severity__c = severity,
                Status__c = 'Open',
                Violation_Date__c = System.now()
            );
            
            insert violation;
            System.debug('Created compliance violation: ' + violation.Id);
            return violation.Id;
            
        } catch(Exception e) {
            System.debug('Error creating compliance violation: ' + e.getMessage());
            return null;
        }
    }
    
    /**
     * @description Create violation for unauthorized access attempt
     * @param patientId - Patient being accessed
     * @param fieldName - Field attempted to access/modify
     * @param action - Action attempted (read/write)
     * @return Id - Violation record ID
     */
    public static Id createUnauthorizedAccessViolation(Id patientId, String fieldName, String action) {
        String description = String.format(
            'Unauthorized {0} attempt on {1} field by user {2} ({3})',
            new List<String>{
                action,
                fieldName,
                UserInfo.getName(),
                UserInfo.getUsername()
            }
        );
        
        return createViolation(
            patientId,
            'Unauthorized Access Attempt',
            description,
            'High'
        );
    }
    
    /**
     * @description Check if user has valid access request for sensitive field
     * @param userId - User requesting access
     * @param patientId - Patient record
     * @param fieldName - Sensitive field (SSN or Medical Record Number)
     * @return Boolean - True if valid approved request exists
     */
    public static Boolean hasValidAccessRequest(Id userId, Id patientId, String fieldName) {
        List<Sensitive_Field_Access_Request__c> requests = [
            SELECT Id, Expiration_Date__c
            FROM Sensitive_Field_Access_Request__c
            WHERE Requested_By__c = :userId
            AND Patient__c = :patientId
            AND Field_Name__c = :fieldName
            AND Status__c = 'Approved'
            AND Access_Granted__c = true
            AND Expiration_Date__c >= :System.now()
            LIMIT 1
        ];
        
        return !requests.isEmpty();
    }
    
    /**
     * @description Validate sensitive field access (combines permission + request)
     * @param userId - User attempting access
     * @param patientId - Patient record
     * @param fieldName - Field being accessed
     * @return Boolean - True if access is allowed
     */
    public static Boolean validateSensitiveFieldAccess(Id userId, Id patientId, String fieldName) {
        // First check HIPAA permission
        if(hasHIPAAPermission(userId)) {
            System.debug('User has HIPAA permission, access granted');
            return true;
        }
        
        // Check for valid access request
        if(hasValidAccessRequest(userId, patientId, fieldName)) {
            System.debug('User has valid access request, access granted');
            return true;
        }
        
        // No valid access
        System.debug('User does not have permission or valid request');
        return false;
    }
    
    /**
     * @description Bulk validation for sensitive field changes
     * @param oldMap - Trigger.oldMap
     * @param newPatients - Trigger.new
     * @param sensitiveFields - Set of field API names to check
     * @return Map<Id, String> - Map of Patient ID to error message (empty if no errors)
     */
    public static Map<Id, String> validateBulkSensitiveFieldChanges(
        Map<Id, Patient__c> oldMap, 
        List<Patient__c> newPatients,
        Set<String> sensitiveFields
    ) {
        Map<Id, String> errors = new Map<Id, String>();
        Id currentUserId = UserInfo.getUserId();
        Boolean hasHIPAA = hasHIPAAPermission(currentUserId);
        
        // If user has HIPAA permission, no validation needed
        if(hasHIPAA) {
            return errors;
        }
        
        // Check each patient
        for(Patient__c patient : newPatients) {
            Patient__c oldPatient = oldMap != null ? oldMap.get(patient.Id) : null;
            
            for(String fieldName : sensitiveFields) {
                Boolean fieldChanged = false;
                
                // Check if field changed
                if(oldPatient == null) {
                    // Insert: check if field has value
                    fieldChanged = patient.get(fieldName) != null;
                } else {
                    // Update: check if value changed
                    fieldChanged = patient.get(fieldName) != oldPatient.get(fieldName);
                }
                
                if(fieldChanged) {
                    // Check for valid access request
                    if(!hasValidAccessRequest(currentUserId, patient.Id, fieldName)) {
                        String fieldLabel = fieldName.replace('__c', '').replace('_', ' ');
                        errors.put(patient.Id, 'You do not have permission to modify ' + fieldLabel);

                        // Buffer a violation record to be inserted later in the transaction.
                        String descriptionText = 'Unauthorized write attempt on field ' + fieldName + ' by user ' + UserInfo.getName();
                        bufferViolation(patient.Id, 'Unauthorized Access Attempt', descriptionText, 'High');

                        // Revert the field on the incoming record so the unauthorized change
                        // does not persist. For inserts, null out the field; for updates,
                        // reset to the old value to effectively block the change while
                        // allowing the transaction to commit and the violation to be recorded.
                        if(oldPatient == null) {
                            patient.put(fieldName, null);
                        } else {
                            patient.put(fieldName, oldPatient.get(fieldName));
                        }
                    }
                }
            }
        }
        
        return errors;
    }

    /**
     * @description Add a violation record to the in-memory buffer for later insertion.
     */
    public static void bufferViolation(Id patientId, String violationType, String description, String severity) {
        violationBuffer.add(new Compliance_Violation__c(
            Patient__c = patientId,
            Violation_Type__c = violationType,
            Description__c = description,
            User__c = UserInfo.getUserId(),
            Severity__c = severity,
            Status__c = 'Open',
            Violation_Date__c = System.now()
        ));
    }

    /**
     * @description Insert any buffered violations and clear the buffer. Call from an
     * after-trigger handler (e.g., in `PatientTriggerHelper.handleAfterInsert/Update`).
     * Uses Database.insert with allOrNone=false so partial failures don't block all violations.
     */
    public static void flushBufferedViolations() {
        if(violationBuffer.isEmpty()) {
            return;
        }
        try {
            // Use allOrNone=false to allow partial inserts (some may fail but others succeed)
            Database.SaveResult[] results = Database.insert(violationBuffer, false);
            
            Integer successCount = 0;
            Integer failureCount = 0;
            for(Database.SaveResult sr : results) {
                if(sr.isSuccess()) {
                    successCount++;
                    System.debug('Inserted compliance violation: ' + sr.getId());
                } else {
                    failureCount++;
                    System.debug('Failed to insert violation: ' + sr.getErrors());
                }
            }
            
            System.debug('Compliance violations: ' + successCount + ' inserted, ' + failureCount + ' failed');
            violationBuffer.clear();
        } catch(Exception e) {
            // Log but do not throw so we don't interrupt the caller
            System.debug('Error flushing buffered compliance violations: ' + e.getMessage());
        }
    }
    
    /**
     * @description Clear permission cache (useful for testing)
     */
    @TestVisible
    private static void clearCache() {
        userPermissionCache.clear();
    }
}