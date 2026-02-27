/**
 * @description Controller for Patient Status Wizard LWC
 * Handles patient search, validation, and status updates
 */
public with sharing class PatientStatusWizardController {
    
    /**
     * @description Search for patients by name or MRN
     * @param searchKey Search term (minimum 2 characters)
     * @return List of matching patients
     */
    @AuraEnabled(cacheable=true)
    public static List<Patient__c> searchPatients(String searchKey) {
        try {
            String searchPattern = '%' + String.escapeSingleQuotes(searchKey) + '%';
            
            return [
                SELECT Id, First_Name__c, Last_Name__c, Medical_Record_Number__c,
                       Date_of_Birth__c, Status__c, Age__c
                FROM Patient__c
                WHERE (First_Name__c LIKE :searchPattern 
                   OR Last_Name__c LIKE :searchPattern
                   OR Medical_Record_Number__c LIKE :searchPattern)
                AND Status__c != 'Archived'
                ORDER BY Last_Name__c, First_Name__c
                LIMIT 20
            ];
        } catch (Exception e) {
            throw new AuraHandledException('Error searching patients: ' + e.getMessage());
        }
    }
    
    /**
     * @description Get detailed patient information
     * @param patientId Patient record ID
     * @return Patient record with related data
     */
    @AuraEnabled(cacheable=false)
    public static Patient__c getPatientDetails(Id patientId) {
        try {
            return [
                SELECT Id, Name, First_Name__c, Last_Name__c, Medical_Record_Number__c,
                       Date_of_Birth__c, Status__c, Age__c, Email__c, Phone__c,
                       Emergency_Contact_Name__c, Emergency_Contact_Phone__c,
                       Primary_Care_Physician__c, Primary_Care_Physician__r.Name
                FROM Patient__c
                WHERE Id = :patientId
                LIMIT 1
            ];
        } catch (Exception e) {
            throw new AuraHandledException('Error fetching patient details: ' + e.getMessage());
        }
    }
    
    /**
     * @description Validate status change before applying
     * @param patientId Patient record ID
     * @param newStatus Proposed new status
     * @return Map containing validation results
     */
    @AuraEnabled(cacheable=false)
    public static Map<String, Object> validateStatusChange(Id patientId, String newStatus) {
        try {
            Map<String, Object> result = new Map<String, Object>();
            
            // Get patient details
            Patient__c patient = [
                SELECT Id, Status__c, Emergency_Contact_Name__c, Emergency_Contact_Phone__c,
                       Primary_Care_Physician__c
                FROM Patient__c
                WHERE Id = :patientId
                LIMIT 1
            ];
            
            // Check emergency contact
            Boolean hasEmergencyContact = String.isNotBlank(patient.Emergency_Contact_Name__c) 
                                       && String.isNotBlank(patient.Emergency_Contact_Phone__c);
            result.put('hasEmergencyContact', hasEmergencyContact);
            
            if (hasEmergencyContact) {
                result.put('emergencyContactMessage', 'Emergency contact information is complete.');
            } else {
                result.put('emergencyContactMessage', 'Emergency contact information is missing or incomplete.');
            }
            
            // Validate transition
            Map<String, Set<String>> validTransitions = new Map<String, Set<String>>{
                'New' => new Set<String>{'Active'},
                'Active' => new Set<String>{'Inactive'},
                'Inactive' => new Set<String>{'Archived'},
                'Archived' => new Set<String>()
            };
            
            Set<String> allowedStatuses = validTransitions.get(patient.Status__c);
            Boolean isValidTransition = (allowedStatuses != null && allowedStatuses.contains(newStatus));
            result.put('isValidTransition', isValidTransition);
            
            // Check future appointments
            List<Appointment__c> futureAppointments = [
                SELECT Id
                FROM Appointment__c
                WHERE Patient__c = :patientId
                AND Appointment_Date__c >= :System.now()
                AND Status__c = 'Scheduled'
            ];
            
            result.put('hasFutureAppointments', !futureAppointments.isEmpty());
            result.put('futureAppointmentsCount', futureAppointments.size());
            
            if (futureAppointments.isEmpty()) {
                result.put('appointmentsMessage', 'No future appointments scheduled.');
            } else {
                result.put('appointmentsMessage', futureAppointments.size() + ' future appointment(s) will be cancelled if status becomes Inactive.');
            }
            
            // Check primary care physician
            result.put('hasPrimaryCarePhysician', patient.Primary_Care_Physician__c != null);
            
            if (patient.Primary_Care_Physician__c != null && newStatus == 'Active') {
                result.put('notificationMessage', 'Primary care physician will be notified via task and email.');
            } else {
                result.put('notificationMessage', 'No notifications will be sent.');
            }
            
            return result;
            
        } catch (Exception e) {
            throw new AuraHandledException('Error validating status change: ' + e.getMessage());
        }
    }
    
    /**
     * @description Update patient status with reason
     * @param patientId Patient record ID
     * @param newStatus New status value
     * @param reason Optional reason for status change
     * @return Success message
     */
    @AuraEnabled(cacheable=false)
    public static String updatePatientStatus(Id patientId, String newStatus, String reason) {
        try {
            // Get current patient
            Patient__c patient = [
                SELECT Id, Status__c, Emergency_Contact_Name__c, Emergency_Contact_Phone__c
                FROM Patient__c
                WHERE Id = :patientId
                LIMIT 1
            ];
            
            // Validate emergency contact for Active status
            if (newStatus == 'Active') {
                if (String.isBlank(patient.Emergency_Contact_Name__c) || 
                    String.isBlank(patient.Emergency_Contact_Phone__c)) {
                    throw new AuraHandledException('Active patients must have both Emergency Contact Name and Emergency Contact Phone.');
                }
            }
            
            // Validate transition
            Map<String, Set<String>> validTransitions = new Map<String, Set<String>>{
                'New' => new Set<String>{'Active'},
                'Active' => new Set<String>{'Inactive'},
                'Inactive' => new Set<String>{'Archived'},
                'Archived' => new Set<String>()
            };
            
            Set<String> allowedStatuses = validTransitions.get(patient.Status__c);
            if (allowedStatuses == null || !allowedStatuses.contains(newStatus)) {
                throw new AuraHandledException('Invalid status transition: ' + patient.Status__c + ' → ' + newStatus + '. Valid path: New → Active → Inactive → Archived');
            }
            
            // Update status
            patient.Status__c = newStatus;
            update patient;
            
            // Log reason if provided (for audit trail)
            if (String.isNotBlank(reason)) {
                System.debug('Status change reason: ' + reason);
                // You could create a custom log record here if needed
            }
            
            return 'Patient status updated successfully';
            
        } catch (DmlException e) {
            throw new AuraHandledException('Error updating patient status: ' + e.getDmlMessage(0));
        } catch (Exception e) {
            throw new AuraHandledException('Error updating patient status: ' + e.getMessage());
        }
    }
}