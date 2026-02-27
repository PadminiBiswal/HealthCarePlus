/**
 * @description Controller for Audit Trail Viewer LWC
 */
public with sharing class AuditTrailController {
    
    @AuraEnabled(cacheable=false)
    public static Map<String, Object> searchAuditLogs(
        String patientName,
        String mrn,
        String fieldChanged,
        String changeType,
        String fromDate,
        String toDate,
        String accessLevel,
        Integer pageNumber,
        Integer pageSize
    ) {
        try {
            Map<String, Object> result = new Map<String, Object>();
            
            // Build the WHERE clause
            List<String> whereClauses = new List<String>{'Id != null'};
            
            if (String.isNotBlank(patientName)) {
                whereClauses.add('Patient__r.Name LIKE \'%' + String.escapeSingleQuotes(patientName) + '%\'');
            }
            
            if (String.isNotBlank(mrn)) {
                whereClauses.add('Patient__r.Medical_Record_Number__c LIKE \'%' + String.escapeSingleQuotes(mrn) + '%\'');
            }
            
            if (String.isNotBlank(fieldChanged)) {
                whereClauses.add('Field_Changed__c = \'' + String.escapeSingleQuotes(fieldChanged) + '\'');
            }
            
            if (String.isNotBlank(changeType)) {
                whereClauses.add('Change_Type__c = \'' + String.escapeSingleQuotes(changeType) + '\'');
            }
            
            if (String.isNotBlank(fromDate)) {
                whereClauses.add('Changed_Date__c >= ' + fromDate + 'T00:00:00Z');
            }
            
            if (String.isNotBlank(toDate)) {
                whereClauses.add('Changed_Date__c <= ' + toDate + 'T23:59:59Z');
            }
            
            if (String.isNotBlank(accessLevel)) {
                whereClauses.add('Access_Level__c = \'' + String.escapeSingleQuotes(accessLevel) + '\'');
            }
            
            String whereClause = String.join(whereClauses, ' AND ');
            
            // Main query
            String query = 'SELECT Id, Patient__c, Patient__r.Name, Patient__r.Medical_Record_Number__c, ' +
                          'Field_Changed__c, Old_Value__c, New_Value__c, Changed_By__c, Changed_By__r.Name, ' +
                          'Changed_Date__c, Change_Type__c, Access_Level__c ' +
                          'FROM Audit_Log__c ' +
                          'WHERE ' + whereClause + ' ' +
                          'ORDER BY Changed_Date__c DESC ' +
                          'LIMIT ' + pageSize + ' OFFSET ' + ((pageNumber - 1) * pageSize);
            
            System.debug('Executing query: ' + query);
            List<Audit_Log__c> logs = Database.query(query);
            
            // Count query using same WHERE clause
            String countQuery = 'SELECT COUNT() FROM Audit_Log__c WHERE ' + whereClause;
            Integer totalRecords = Database.countQuery(countQuery);
            
            // Optimized statistics queries - limit to reasonable numbers
            Integer restrictedCount = 0;
            Integer standardCount = 0;
            Integer uniqueUsersCount = 0;
            
            try {
                restrictedCount = [SELECT COUNT() FROM Audit_Log__c WHERE Access_Level__c = 'Restricted' LIMIT 50000];
            } catch (Exception e) {
                System.debug('Error counting restricted: ' + e.getMessage());
            }
            
            try {
                standardCount = [SELECT COUNT() FROM Audit_Log__c WHERE Access_Level__c = 'Standard' LIMIT 50000];
            } catch (Exception e) {
                System.debug('Error counting standard: ' + e.getMessage());
            }
            
            try {
                // Get unique users more efficiently using aggregate query
                AggregateResult[] groupedResults = [
                    SELECT COUNT(Id) cnt 
                    FROM Audit_Log__c 
                    WHERE Changed_By__c != null 
                    GROUP BY Changed_By__c
                    LIMIT 10000
                ];
                uniqueUsersCount = groupedResults.size();
            } catch (Exception e) {
                System.debug('Error counting unique users: ' + e.getMessage());
            }
            
            result.put('logs', logs);
            result.put('totalRecords', totalRecords);
            result.put('restrictedCount', restrictedCount);
            result.put('standardCount', standardCount);
            result.put('uniqueUsersCount', uniqueUsersCount);
            
            System.debug('Returning result with ' + logs.size() + ' logs');
            return result;
            
        } catch (Exception e) {
            System.debug('ERROR in searchAuditLogs: ' + e.getMessage());
            System.debug('Stack trace: ' + e.getStackTraceString());
            throw new AuraHandledException('Error searching audit logs: ' + e.getMessage());
        }
    }
    
    @AuraEnabled(cacheable=false)
    public static List<Audit_Log__c> exportAuditLogs(
        String patientName,
        String mrn,
        String fieldChanged,
        String changeType,
        String fromDate,
        String toDate,
        String accessLevel
    ) {
        try {
            List<String> whereClauses = new List<String>{'Id != null'};
            
            if (String.isNotBlank(patientName)) {
                whereClauses.add('Patient__r.Name LIKE \'%' + String.escapeSingleQuotes(patientName) + '%\'');
            }
            
            if (String.isNotBlank(mrn)) {
                whereClauses.add('Patient__r.Medical_Record_Number__c LIKE \'%' + String.escapeSingleQuotes(mrn) + '%\'');
            }
            
            if (String.isNotBlank(fieldChanged)) {
                whereClauses.add('Field_Changed__c = \'' + String.escapeSingleQuotes(fieldChanged) + '\'');
            }
            
            if (String.isNotBlank(changeType)) {
                whereClauses.add('Change_Type__c = \'' + String.escapeSingleQuotes(changeType) + '\'');
            }
            
            if (String.isNotBlank(fromDate)) {
                whereClauses.add('Changed_Date__c >= ' + fromDate + 'T00:00:00Z');
            }
            
            if (String.isNotBlank(toDate)) {
                whereClauses.add('Changed_Date__c <= ' + toDate + 'T23:59:59Z');
            }
            
            if (String.isNotBlank(accessLevel)) {
                whereClauses.add('Access_Level__c = \'' + String.escapeSingleQuotes(accessLevel) + '\'');
            }
            
            String query = 'SELECT Id, Patient__c, Patient__r.Name, Patient__r.Medical_Record_Number__c, ' +
                          'Field_Changed__c, Old_Value__c, New_Value__c, Changed_By__c, Changed_By__r.Name, ' +
                          'Changed_Date__c, Change_Type__c, Access_Level__c ' +
                          'FROM Audit_Log__c ' +
                          'WHERE ' + String.join(whereClauses, ' AND ') + ' ' +
                          'ORDER BY Changed_Date__c DESC LIMIT 10000';
            
            return Database.query(query);
            
        } catch (Exception e) {
            throw new AuraHandledException('Error exporting audit logs: ' + e.getMessage());
        }
    }
}