/**
 * @description Controller for Patient List Security LWC
 * Returns patient data with security indicators
 */
public with sharing class PatientListSecurityController {
    
    /**
     * @description Get all patients with security indicators
     * @return List of patients with violation and request counts
     */
    @AuraEnabled(cacheable=true)
    public static List<PatientSecurityWrapper> getPatientSecurityData() {
        try {
            List<PatientSecurityWrapper> wrapperList = new List<PatientSecurityWrapper>();
            
            // Get all patients (excluding Archived)
            List<Patient__c> patients = [
                SELECT Id, First_Name__c, Last_Name__c, Medical_Record_Number__c,
                       Status__c, Date_of_Birth__c
                FROM Patient__c
                WHERE Status__c != 'Archived'
                ORDER BY Last_Name__c, First_Name__c
                LIMIT 1000
            ];
            
            // Get patient IDs
            Set<Id> patientIds = new Set<Id>();
            for (Patient__c patient : patients) {
                patientIds.add(patient.Id);
            }
            
            // Get violation counts per patient
            Map<Id, Integer> violationCountMap = getViolationCounts(patientIds);
            
            // Get pending request counts per patient
            Map<Id, Integer> requestCountMap = getPendingRequestCounts(patientIds);
            
            // Build wrapper objects
            for (Patient__c patient : patients) {
                PatientSecurityWrapper wrapper = new PatientSecurityWrapper();
                wrapper.id = patient.Id;
                wrapper.firstName = patient.First_Name__c;
                wrapper.lastName = patient.Last_Name__c;
                wrapper.medicalRecordNumber = patient.Medical_Record_Number__c;
                wrapper.status = patient.Status__c;
                wrapper.dateOfBirth = patient.Date_of_Birth__c;
                wrapper.violationCount = violationCountMap.containsKey(patient.Id) ? 
                                        violationCountMap.get(patient.Id) : 0;
                wrapper.requestCount = requestCountMap.containsKey(patient.Id) ? 
                                      requestCountMap.get(patient.Id) : 0;
                
                wrapperList.add(wrapper);
            }
            
            return wrapperList;
            
        } catch (Exception e) {
            throw new AuraHandledException('Error retrieving patient security data: ' + e.getMessage());
        }
    }
    
    /**
     * @description Get violation counts per patient
     * @param patientIds Set of patient IDs
     * @return Map of patient ID to violation count
     */
    private static Map<Id, Integer> getViolationCounts(Set<Id> patientIds) {
        Map<Id, Integer> countMap = new Map<Id, Integer>();
        
        List<AggregateResult> results = [
            SELECT Patient__c, COUNT(Id) violationCount
            FROM Compliance_Violation__c
            WHERE Patient__c IN :patientIds
            AND Status__c IN ('Open', 'Critical')
            GROUP BY Patient__c
        ];
        
        for (AggregateResult ar : results) {
            Id patientId = (Id)ar.get('Patient__c');
            Integer count = (Integer)ar.get('violationCount');
            countMap.put(patientId, count);
        }
        
        return countMap;
    }
    
    /**
     * @description Get pending access request counts per patient
     * @param patientIds Set of patient IDs
     * @return Map of patient ID to request count
     */
    private static Map<Id, Integer> getPendingRequestCounts(Set<Id> patientIds) {
        Map<Id, Integer> countMap = new Map<Id, Integer>();
        
        List<AggregateResult> results = [
            SELECT Patient__c, COUNT(Id) requestCount
            FROM Sensitive_Field_Access_Request__c
            WHERE Patient__c IN :patientIds
            AND Status__c = 'Pending'
            GROUP BY Patient__c
        ];
        
        for (AggregateResult ar : results) {
            Id patientId = (Id)ar.get('Patient__c');
            Integer count = (Integer)ar.get('requestCount');
            countMap.put(patientId, count);
        }
        
        return countMap;
    }
    
    /**
     * @description Wrapper class for patient security data
     */
    public class PatientSecurityWrapper {
        @AuraEnabled public Id id;
        @AuraEnabled public String firstName;
        @AuraEnabled public String lastName;
        @AuraEnabled public String medicalRecordNumber;
        @AuraEnabled public String status;
        @AuraEnabled public Date dateOfBirth;
        @AuraEnabled public Integer violationCount;
        @AuraEnabled public Integer requestCount;
    }
}