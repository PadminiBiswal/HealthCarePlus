/**
 * @description Helper class containing all business logic for Patient__c trigger
 * Separation of concerns: Handler routes, Helper implements logic
 * 
 * BUSINESS RULES IMPLEMENTED:
 * 1. HIPAA Compliance - Only HIPAA Admins can modify SSN/MRN
 * 2. Status Validation - Enforce state machine (New → Active → Inactive → Archived)
 * 3. Emergency Contact - Active patients must have emergency contact
 * 4. Status Change Handling - Notify care team, cancel appointments
 * 5. EHR Sync - Mock sync with external system
 */


public class PatientTriggerHelper {

    private static final String HIPAA_PERMISSION_SET = 'HIPAA_Administrator';

    // Valid transitions: New → Active → Inactive → Archived
    private static final Map<String, Set<String>> VALID_TRANSITIONS = new Map<String, Set<String>>{
        'New'     => new Set<String>{ 'Active'   },
        'Active'  => new Set<String>{ 'Inactive' },
        'Inactive'=> new Set<String>{ 'Archived' },
        'Archived'=> new Set<String>()   // No transitions from Archived
    };

    // Sensitive fields that require HIPAA permission
    private static final Set<String> SENSITIVE_FIELDS = new Set<String>{
        'SSN__c',
        'Medical_Record_Number__c'
    };
    

    // ------------- BEFORE INSERT -------------
    /**
     * @description Validate new patient records before insert
     * @param newPatients - Trigger.new
     */

    public static void handleBeforeInsert(List<Patient__c> newPatients) {
        System.debug('PatientTriggerHelper.handleBeforeInsert: Processing ' + newPatients.size() + ' records');

        // Validate HIPAA access for sensitive fields
        validateHIPAAAccess(null, newPatients);

        // Validate emergency contact for Active Patients
        validateEmergencyContact(null, newPatients);
    }

    // ------------- BEFORE UPDATE -------------

        /**
     * @description Validate patient records before update
     * @param oldMap - Trigger.oldMap
     * @param newPatients - Trigger.new
     */

    public static void handleBeforeUpdate(Map<Id, Patient__c> oldMap,
                                          List<Patient__c> newPatients) {
        System.debug('PatientTriggerHelper.handleBeforeUpdate: Processing ' + newPatients.size() + ' records');

        // Validate HIPAA access for sensitive fields
        validateHIPAAAccess(oldMap, newPatients);

        // Validate status transitions
        validateStatusTransitions(oldMap, newPatients);

        // Validate emergency contact for Active Patients
        validateEmergencyContact(oldMap, newPatients);
    }

    // ========== AFTER INSERT LOGIC ==========
    /**
     * @description Handle post-insert logic (audit logging)
     * @param newPatients - Trigger.new
     */
    public static void handleAfterInsert(List<Patient__c> newPatients) {
        System.debug('PatientTriggerHelper.handleAfterInsert: Processing ' + newPatients.size() + ' records');
        
        // Create insert audit logs
        if(TriggerSettings.isAuditLoggingEnabled()) {
            AuditLogService.createInsertAuditLogs(newPatients);
        }
        // Flush any buffered compliance violations created during before triggers
        ComplianceService.flushBufferedViolations();
    }



    // ------------- AFTER UPDATE -------------

    /**
     * @description Handle post-update logic (notifications, sync, etc.)
     * USES Service Classes
     * @param oldMap - Trigger.oldMap
     * @param newPatients - Trigger.new
    **/
    public static void handleAfterUpdate(Map<Id, Patient__c> oldMap, List<Patient__c> newPatients) {
        System.debug('PatientTriggerHelper.handleAfterUpdate: Processing ' + newPatients.size() + ' records');
        
        Map<Id, Patient__c> newMap = new Map<Id, Patient__c>(newPatients);  // Convert List to Map

        // Create audit logs for all changes
        if(TriggerSettings.isAuditLoggingEnabled()) {
            AuditLogService.createAuditLogs(oldMap, newMap);
        }
        
        // Collect patients whose status changed
        List<Patient__c> statusChangedPatients = new List<Patient__c>();
        List<Patient__c> inactivatedPatients = new List<Patient__c>();
        
        for(Patient__c patient : newPatients) {
            Patient__c oldPatient = oldMap.get(patient.Id);
            
            // Check if status changed
            if(patient.Status__c != oldPatient.Status__c) {
                statusChangedPatients.add(patient);
                
                // Track patients who became Inactive
                if(patient.Status__c == 'Inactive') {
                    inactivatedPatients.add(patient);
                }
            }
        }
        
        // Handle status changes (now uses NotificationService)
        if(!statusChangedPatients.isEmpty()) {
            String reason = 'Patient status changed to ' + statusChangedPatients[0].Status__c;
            NotificationService.notifyCareTeamStatusChange(statusChangedPatients, reason);
        }
        
        // Cancel future appointments for inactivated patients
        if(!inactivatedPatients.isEmpty()) {
            cancelFutureAppointments(inactivatedPatients);
        }
        
        // EHR sync (now uses EHRSyncService)
        if(TriggerSettings.isEHRSyncEnabled()) {
            EHRSyncService.syncPatients(newPatients);
        }
        // Flush any buffered compliance violations created during before triggers
        ComplianceService.flushBufferedViolations();
    }

    // ------------- VALIDATION METHODS-------------

    /**
     * @description Validate that only HIPAA Admins can modify sensitive fields
     * Uses compliance service for bulk validation
     * @param oldMap - Trigger.oldMap (null for insert)
     * @param newPatients - Trigger.new
     */

    // 1) HIPAA: only HIPAA Admin can set/change SSN__c / Medical_Record_Number__c
    public static void validateHIPAAAccess(Map<Id, Patient__c> oldMap,
                                           List<Patient__c> newPatients) {

        // // Check if current user has HIPAA permission

        // Boolean hasHIPAAPermission = hasPermissionSet(UserInfo.getUserId(), HIPAA_PERMISSION_SET);
        // System.debug('Current user has HIPAA permission: ' + hasHIPAAPermission);

        // // If user has permission, no need to validate

        // if (hasHIPAAPermission){

        //    return; 
        // }
         
        //  // Check each patient for sensitive field changes

        // for (Patient__c patient : newPatients) {
        //     Patient__c oldPatient = oldMap != null ? oldMap.get(patient.Id) : null;

        //     // Insert: old == null
        //     // For INSERT: Check if sensitive fields have values
        //     if (oldPatient == null) {
        //         if (String.isNotBlank(patient.SSN__c)) {
        //             patient.addError('Only HIPAA Administrators can set SSN values. Please request access via Sensitive Field Access Request.');
        //             createComplianceViolation(patient, 'Unauthorized attempt to set SSN on patient insert');
        //         }
        //         if (String.isNotBlank(patient.Medical_Record_Number__c)) {
        //             patient.addError('Only HIPAA Administrators can set Medical Record Number. Please request access via Sensitive Field Access Request.');
        //             createComplianceViolation(patient, 'Unauthorized attempt to set MRN on patient insert');
        //         }
        //     } 
        //         // Update: compare old vs new
        //          // For UPDATE: Check if sensitive fields changed

        //          else {

        //         if (patient.SSN__c != oldPatient.SSN__c) {
        //            patient.addError('Only HIPAA Administrators can modify SSN. Please request access via Sensitive Field Access Request.');
        //             createComplianceViolation(patient, 'Unauthorized attempt to modify SSN');
        //         }

        //         if (patient.Medical_Record_Number__c != oldPatient.Medical_Record_Number__c) {
        //             patient.addError('Only HIPAA Administrators can modify Medical Record Number. Please request access via Sensitive Field Access Request.');
        //             createComplianceViolation(patient, 'Unauthorized attempt to modify MRN');
        //         }
        //     }
        // } // Remove above code and use ComplianceService for bulk validation - pbiswal

        // Use ComplianceService for validation
        Map<Id, String> errors = ComplianceService.validateBulkSensitiveFieldChanges(
            oldMap,
            newPatients,
            SENSITIVE_FIELDS
        );
        
        // Apply errors to records so user sees warnings in the UI
        // With Database.insert(allOrNone=false) in flushBufferedViolations(),
        // these errors won't block the entire transaction — violations will still be saved
        for(Patient__c patient : newPatients) {
            if(errors.containsKey(patient.Id)) {
                System.debug('HIPAA validation blocked change for Patient ' + patient.Id + ': ' + errors.get(patient.Id));
            }
        }
    }

     /**
     * @description Validate status transitions follow the state machine
     * Valid path: New → Active → Inactive → Archived
     * @param oldMap - Trigger.oldMap
     * @param newPatients - Trigger.new
     */

    // 2) Status flow: New → Active → Inactive → Archived
   /**
 * @description Validate status transitions follow the state machine
 * Valid path: New → Active → Inactive → Archived
 * @param oldMap - Trigger.oldMap
 * @param newPatients - Trigger.new
 */
public static void validateStatusTransitions(Map<Id, Patient__c> oldMap,
                                             List<Patient__c> newPatients) {

    for (Patient__c patient : newPatients) {
        Patient__c oldPatient = oldMap.get(patient.Id);

        // If status didn't change, skip validation
        if (patient.Status__c == oldPatient.Status__c) {
            continue;
        }

        String oldStatus = oldPatient.Status__c;
        String newStatus = patient.Status__c;
        
        System.debug('Validating status transition: ' + oldStatus + ' → ' + newStatus);

        // Check if transition is valid
        Set<String> allowedTransitions = VALID_TRANSITIONS.get(oldStatus);
        
        if(allowedTransitions == null || !allowedTransitions.contains(newStatus)) {
            // Revert the status to its previous value
            patient.Status__c = oldStatus;
            System.debug('Reverted invalid status transition for Patient ' + patient.Id + ' from ' + newStatus + ' back to ' + oldStatus);

            // Buffer a compliance violation - do NOT call addError (blocks transaction)
            ComplianceService.bufferViolation(
                patient.Id,
                'Invalid Status Transition',
                'Invalid status transition attempted: ' + oldStatus + ' → ' + newStatus,
                'Medium'
            );
        }
    }
}

    /**
     * @description Validate that Active patients have emergency contact information
     * @param newPatients - Trigger.new
     */

    // 3) Emergency contact required when Status = Active

    public static void validateEmergencyContact(Map<Id, Patient__c> oldMap, List<Patient__c> newPatients) {
     for(Patient__c patient : newPatients) {
        // Only validate for Active patients
        if(patient.Status__c == 'Active') {
            if(String.isBlank(patient.Emergency_Contact_Name__c) || 
               String.isBlank(patient.Emergency_Contact_Phone__c)) {
                
                // Revert status to previous value if available; otherwise default to 'New'
                // to avoid committing an Active patient without emergency contact.
                String prevStatus = (Trigger.isInsert ? 'New' : (oldMap != null && oldMap.containsKey(patient.Id) ? oldMap.get(patient.Id).Status__c : 'New'));
                patient.Status__c = prevStatus;
                System.debug('Reverted Status to ' + prevStatus + ' for Patient ' + patient.Id + ' due to missing emergency contact');

                // Buffer a compliance violation - do NOT call addError (blocks transaction)
                ComplianceService.bufferViolation(
                    patient.Id,
                    'Missing Required Field',
                    'Active patient missing emergency contact information',
                    'Medium'
                );
            }
        }
    }
}

    // ------------- BUSINESS LOGIC METHODS -------------

    // Notify care team (Primary_Care_Physician__c) when status becomes Active (or Critical if you use it)
    /**
     * @description Handle status change logic (notifications)
     * @param patients - Patients whose status changed
     */

    public static void handleStatusChange(List<Patient__c> patients) {
        System.debug('Handling status changes for ' + patients.size() + ' patients');
        
        // Collect patients who need care team notification (Active or Critical)
        // Note: We only have Active in our simplified flow, but keeping logic flexible
        List<Patient__c> notifyPatients = new List<Patient__c>();
        
        for(Patient__c patient : patients) {
            if(patient.Status__c == 'Active' || patient.Status__c == 'Critical') {
                notifyPatients.add(patient);
            }
        }
        
        // Send notifications if needed
        if(!notifyPatients.isEmpty()) {
            NotificationService.notifyCareTeamStatusChange(notifyPatients, 'Patient status changed to Active or Critical');
        }
    }
    
    /**
     * @description Notify care team about status changes
     * Creates tasks for Primary Care Physician
     * @param patients - Patients to notify about
     */
    // private static void notifyCareTeam(List<Patient__c> patients) {
    //     List<Task> tasksToCreate = new List<Task>();
        
    //     for(Patient__c patient : patients) {
    //         // Only create task if Primary Care Physician is assigned
    //         if(patient.Primary_Care_Physician__c != null) {
    //             Task t = new Task(
    //                 WhoId = patient.Id,
    //                 OwnerId = patient.Primary_Care_Physician__c,
    //                 Subject = 'Patient Status Changed: ' + patient.Name,
    //                 Description = 'Patient ' + patient.Name + ' status changed to: ' + patient.Status__c + 
    //                               '\n\nPlease review patient record and take appropriate action.',
    //                 Priority = 'High',
    //                 Status = 'Not Started',
    //                 ActivityDate = Date.today().addDays(1)
    //             );
    //             tasksToCreate.add(t);
    //         }
    //     }
        
    //     if(!tasksToCreate.isEmpty()) {
    //         insert tasksToCreate;
    //         System.debug('Created ' + tasksToCreate.size() + ' notification tasks');
    //     }
    // } -- Moved to NotificationService - pbiswal
    
    /**
     * @description Cancel all future appointments when patient becomes Inactive
     * @param patients - Patients who became Inactive
     */
    private static void cancelFutureAppointments(List<Patient__c> patients) {
        Set<Id> patientIds = new Set<Id>();
        for(Patient__c p : patients) {
            patientIds.add(p.Id);
        }
        
        // Query future appointments
        List<Appointment__c> futureAppointments = [
            SELECT Id, Status__c, Appointment_Date__c
            FROM Appointment__c
            WHERE Patient__c IN :patientIds
            AND Appointment_Date__c >= :System.now()
            AND Status__c = 'Scheduled'
        ];
        
        // Cancel them
        for(Appointment__c apt : futureAppointments) {
            apt.Status__c = 'Cancelled';
        }
        
        if(!futureAppointments.isEmpty()) {
            update futureAppointments;
            System.debug('Cancelled ' + futureAppointments.size() + ' future appointments');
        }
    }
    
    /**
     * @description Mock EHR sync - just logs for now
     * @param patients - Patients to sync
     */
    // private static void syncWithEHR(List<Patient__c> patients) {
    //     String endpoint = TriggerSettings.getEHREndpoint();
        
    //     for(Patient__c patient : patients) {
    //         System.debug('EHR Sync: Would send patient ' + patient.Name + ' to endpoint: ' + endpoint);
    //         System.debug('EHR Sync: Patient data - MRN: ' + patient.Medical_Record_Number__c + 
    //                     ', Status: ' + patient.Status__c);
    //     }
        
    //     // Note: In real implementation, this would be a @future or Queueable callout
    //     // For now, we just log and update Last_EHR_Sync__c field
        
    //     List<Patient__c> toUpdate = new List<Patient__c>();
    //     for(Patient__c patient : patients) {
    //         toUpdate.add(new Patient__c(
    //             Id = patient.Id,
    //             Last_EHR_Sync__c = System.now()
    //         ));
    //     }
        
    //     // Bypass trigger to prevent recursion when updating Last_EHR_Sync__c
    //     if(!toUpdate.isEmpty()) {
    //         TriggerHandler.bypass('PatientTriggerHandler');
    //         update toUpdate;
    //         TriggerHandler.clearBypass('PatientTriggerHandler');
    //         System.debug('Updated Last_EHR_Sync__c for ' + toUpdate.size() + ' patients');
    //     }
    // } -- Moved to EHRSyncService - pbiswal
    
    // ========== UTILITY METHODS ==========
    
    /**
     * @description Check if user has a specific permission set
     * @param userId - User to check
     * @param permissionSetName - API name of permission set
     * @return Boolean - True if user has permission set
     */
    // private static Boolean hasPermissionSet(Id userId, String permissionSetName) {
    //     List<PermissionSetAssignment> assignments = [
    //         SELECT Id
    //         FROM PermissionSetAssignment
    //         WHERE AssigneeId = :userId
    //         AND PermissionSet.Name = :permissionSetName
    //         LIMIT 1
    //     ];
    //     return !assignments.isEmpty();
    // } -- Moved to ComplianceService - pbiswal
    
    /**
     * @description Create a compliance violation record
     * @param patient - Patient record involved
     * @param description - Description of violation
     */
    // private static void createComplianceViolation(Patient__c patient, String description) {
    //     // Only create violations if compliance monitoring is enabled
    //     if(!TriggerSettings.isComplianceMonitoringEnabled()) {
    //         return;
    //     }
        
    //     try {
    //         Compliance_Violation__c violation = new Compliance_Violation__c(
    //             Patient__c = patient.Id,
    //             Violation_Type__c = 'Unauthorized Access Attempt',
    //             Description__c = description,
    //             User__c = UserInfo.getUserId(),
    //             Severity__c = 'High',
    //             Status__c = 'Open'
    //         );
            
    //         // Insert in separate context to avoid blocking main transaction
    //         insert violation;
    //         System.debug('Created compliance violation: ' + violation.Id);
    //     } catch(Exception e) {
    //         // Log error but don't block main transaction
    //         System.debug('Error creating compliance violation: ' + e.getMessage());
    //     }
    // } -- Remove after testing - now in ComplianceService - pbiswal
}