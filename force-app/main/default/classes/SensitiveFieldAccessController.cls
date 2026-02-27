/**
 * @description Controller for Sensitive Field Access Request LWC
 * Handles request creation, approval, and retrieval
 */
public with sharing class SensitiveFieldAccessController {
    
    /**
     * @description Search for patients by name or MRN
     * @param searchKey Search term
     * @return List of matching patients
     */
    @AuraEnabled(cacheable=true)
    public static List<Patient__c> searchPatients(String searchKey) {
        try {
            String searchPattern = '%' + String.escapeSingleQuotes(searchKey) + '%';
            
            System.debug('Search Pattern: ' + searchPattern);
            System.debug('Running User: ' + UserInfo.getUserName());
            
            List<Patient__c> results = [
                SELECT Id, First_Name__c, Last_Name__c, Medical_Record_Number__c,
                    Status__c
                FROM Patient__c
                WHERE (First_Name__c LIKE :searchPattern 
                OR Last_Name__c LIKE :searchPattern
                OR Medical_Record_Number__c LIKE :searchPattern)
                AND Status__c != 'Archived'
                ORDER BY Last_Name__c, First_Name__c
                LIMIT 20
            ];
            
            System.debug('Results found: ' + results.size());
            return results;
            
        } catch (Exception e) {
            System.debug('Error Type: ' + e.getTypeName());
            System.debug('Error Message: ' + e.getMessage());
            System.debug('Stack Trace: ' + e.getStackTraceString());
            throw new AuraHandledException('Error searching patients: ' + e.getMessage() + ' | Type: ' + e.getTypeName());
        }
    }
    
    /**
     * @description Check if current user has HIPAA Administrator permissions
     * @return True if user has permission, false otherwise
     */
    @AuraEnabled(cacheable=false)
    public static Boolean checkUserPermissions() {
        try {
            // Check if user has HIPAA_Administrator permission set
            List<PermissionSetAssignment> psa = [
                SELECT Id
                FROM PermissionSetAssignment
                WHERE AssigneeId = :UserInfo.getUserId()
                AND PermissionSet.Name = 'HIPAA_Administrator'
                LIMIT 1
            ];
            
            return !psa.isEmpty();
        } catch (Exception e) {
            return false;
        }
    }
    
    /**
     * @description Create a new access request
     * @param patientId Patient record ID
     * @param fieldName API name of sensitive field
     * @param durationHours Number of hours for access
     * @param reason Business justification
     * @return Created request ID
     */
    @AuraEnabled(cacheable=false)
    public static Id createAccessRequest(Id patientId, String fieldName, Integer durationHours, String reason) {
        try {
            // Validate fieldName against picklist values (allow label->value mapping)
            Schema.DescribeFieldResult d = Sensitive_Field_Access_Request__c.Field_Name__c.getDescribe();
            List<Schema.PicklistEntry> entries = d.getPicklistValues();
            Map<String, String> labelToValue = new Map<String, String>();
            Set<String> allowedValues = new Set<String>();
            for (Schema.PicklistEntry pe : entries) {
                labelToValue.put(pe.getLabel(), pe.getValue());
                allowedValues.add(pe.getValue());
            }

            if (fieldName == null) {
                throw new AuraHandledException('Field name is required. Allowed values: ' + String.join(new List<String>(allowedValues), ', '));
            }

            // Trim and defensively map label->value (case-insensitive on label)
            fieldName = fieldName.trim();
            if (!allowedValues.contains(fieldName)) {
                Boolean mapped = false;
                // try case-sensitive label match first
                if (labelToValue.containsKey(fieldName)) {
                    fieldName = labelToValue.get(fieldName);
                    mapped = true;
                } else {
                    // try case-insensitive label match
                    for (Schema.PicklistEntry pe : entries) {
                        if (pe.getLabel() != null && pe.getLabel().toLowerCase() == fieldName.toLowerCase()) {
                            fieldName = pe.getValue();
                            mapped = true;
                            break;
                        }
                    }
                }

                if (!mapped && !allowedValues.contains(fieldName)) {
                    throw new AuraHandledException('Invalid field name: ' + fieldName + '. Allowed values: ' + String.join(new List<String>(allowedValues), ', '));
                }
            }

            // Additional defensive validation
            if (patientId == null) {
                throw new AuraHandledException('Patient is required.');
            }

            // Verify patient exists
            List<Patient__c> patients = [SELECT Id FROM Patient__c WHERE Id = :patientId LIMIT 1];
            if (patients.isEmpty()) {
                throw new AuraHandledException('Patient not found for Id: ' + String.valueOf(patientId));
            }

            if (durationHours == null || durationHours <= 0) {
                throw new AuraHandledException('Duration (hours) must be provided and greater than 0.');
            }

            if (String.isBlank(reason) || reason.trim().length() < 5) {
                throw new AuraHandledException('Reason is required (minimum 5 characters).');
            }

            Sensitive_Field_Access_Request__c request = new Sensitive_Field_Access_Request__c(
                Patient__c = patientId,
                Requested_By__c = UserInfo.getUserId(),
                Field_Name__c = fieldName,
                Duration_Hours__c = durationHours,
                Reason__c = reason,
                Status__c = 'Pending',
                Access_Granted__c = false
            );

            // Use partial DML to capture detailed DML errors and return helpful messages
            Database.SaveResult[] results = Database.insert(new List<SObject>{request}, false);
            if (results != null && results.size() > 0) {
                Database.SaveResult sr = results[0];
                if (sr.isSuccess()) {
                    return sr.getId();
                } else {
                    // Build detailed error message
                    List<String> msgs = new List<String>();
                    for (Database.Error err : sr.getErrors()) {
                        msgs.add(err.getStatusCode() + ': ' + err.getMessage());
                    }
                    String combined = msgs.isEmpty() ? 'Unknown DML error inserting request.' : String.join(msgs, ' ; ');
                    throw new AuraHandledException('Error creating access request: ' + combined);
                }
            } else {
                throw new AuraHandledException('Error creating access request: unknown insert result.');
            }

        } catch (Exception e) {
            // If the exception is already an AuraHandledException, rethrow it
            if (e instanceof AuraHandledException) {
                throw (AuraHandledException) e;
            }
            throw new AuraHandledException('Error creating access request: ' + e.getMessage());
        }
    }

    /**
     * @description Get picklist values for Field_Name__c on Sensitive_Field_Access_Request__c
     * Returns a list of label/value pairs for client-side dropdowns
     */
    @AuraEnabled(cacheable=true)
    public static List<FieldPicklistValue> getFieldNamePicklistValues() {
        try {
            List<FieldPicklistValue> out = new List<FieldPicklistValue>();
            Schema.DescribeFieldResult d = Sensitive_Field_Access_Request__c.Field_Name__c.getDescribe();
            List<Schema.PicklistEntry> entries = d.getPicklistValues();
            for (Schema.PicklistEntry pe : entries) {
                FieldPicklistValue v = new FieldPicklistValue();
                v.label = pe.getLabel();
                v.value = pe.getValue();
                out.add(v);
            }
            return out;
        } catch (Exception e) {
            throw new AuraHandledException('Error fetching field picklist values: ' + e.getMessage());
        }
    }

    public class FieldPicklistValue {
        @AuraEnabled public String label { get; set; }
        @AuraEnabled public String value { get; set; }
    }
    
    /**
     * @description Get all pending access requests
     * @return List of pending requests
     */
    @AuraEnabled(cacheable=true)
    public static List<Sensitive_Field_Access_Request__c> getPendingRequests() {
        try {
            return [
                SELECT Id, Patient__c, Patient__r.First_Name__c, Patient__r.Last_Name__c,
                       Requested_By__c, Requested_By__r.Name, Field_Name__c,
                       Duration_Hours__c, Reason__c, Status__c, CreatedDate
                FROM Sensitive_Field_Access_Request__c
                WHERE Status__c = 'Pending'
                ORDER BY CreatedDate DESC
                LIMIT 50
            ];
        } catch (Exception e) {
            throw new AuraHandledException('Error fetching pending requests: ' + e.getMessage());
        }
    }
    
    /**
     * @description Get recently processed requests (approved/denied)
     * @return List of processed requests
     */
    @AuraEnabled(cacheable=true)
    public static List<Sensitive_Field_Access_Request__c> getProcessedRequests() {
        try {
            return [
                SELECT Id, Patient__c, Patient__r.First_Name__c, Patient__r.Last_Name__c,
                       Requested_By__c, Requested_By__r.Name, Field_Name__c,
                       Status__c, Approved_By__c, Approved_By__r.Name, 
                       Approved_Date__c, LastModifiedDate
                FROM Sensitive_Field_Access_Request__c
                WHERE Status__c IN ('Approved', 'Denied')
                ORDER BY LastModifiedDate DESC
                LIMIT 20
            ];
        } catch (Exception e) {
            throw new AuraHandledException('Error fetching processed requests: ' + e.getMessage());
        }
    }
    
    /**
     * @description Approve an access request
     * @param requestId Request record ID
     * @return Success message
     */
    @AuraEnabled(cacheable=false)
    public static String approveRequest(Id requestId) {
        try {
            Sensitive_Field_Access_Request__c request = [
                SELECT Id, Duration_Hours__c
                FROM Sensitive_Field_Access_Request__c
                WHERE Id = :requestId
                LIMIT 1
            ];
            
            DateTime expirationDate = System.now().addHours(Integer.valueOf(request.Duration_Hours__c));
            
            request.Status__c = 'Approved';
            request.Access_Granted__c = true;
            request.Approved_By__c = UserInfo.getUserId();
            request.Approved_Date__c = System.now();
            request.Expiration_Date__c = expirationDate;
            
            update request;
            
            return 'Request approved successfully';
            
        } catch (Exception e) {
            throw new AuraHandledException('Error approving request: ' + e.getMessage());
        }
    }
    
    /**
     * @description Deny an access request
     * @param requestId Request record ID
     * @return Success message
     */
    @AuraEnabled(cacheable=false)
    public static String denyRequest(Id requestId) {
        try {
            Sensitive_Field_Access_Request__c request = [
                SELECT Id
                FROM Sensitive_Field_Access_Request__c
                WHERE Id = :requestId
                LIMIT 1
            ];
            
            request.Status__c = 'Denied';
            request.Access_Granted__c = false;
            request.Approved_By__c = UserInfo.getUserId();
            request.Approved_Date__c = System.now();
            
            update request;
            
            return 'Request denied successfully';
            
        } catch (Exception e) {
            throw new AuraHandledException('Error denying request: ' + e.getMessage());
        }
    }
}
