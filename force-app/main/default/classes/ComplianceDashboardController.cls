/**
 * @description Controller for Compliance Dashboard LWC
 */
public with sharing class ComplianceDashboardController {
    
    @AuraEnabled(cacheable=false)
    public static Map<String, Object> getDashboardMetrics() {
        try {
            Map<String, Object> metrics = new Map<String, Object>();
            
            // Total violations
            Integer totalViolations = [SELECT COUNT() FROM Compliance_Violation__c];
            metrics.put('totalViolations', totalViolations);
            
            // Open violations
            Integer openViolations = [SELECT COUNT() FROM Compliance_Violation__c WHERE Status__c = 'Open'];
            metrics.put('openViolations', openViolations);
            
            // Critical violations
            Integer criticalViolations = [SELECT COUNT() FROM Compliance_Violation__c WHERE Severity__c = 'Critical' AND Status__c = 'Open'];
            metrics.put('criticalViolations', criticalViolations);
            
            // Resolved last 30 days
            Date thirtyDaysAgo = Date.today().addDays(-30);
            Integer resolvedLast30Days = [
                SELECT COUNT() 
                FROM Compliance_Violation__c 
                WHERE Status__c = 'Resolved' 
                AND Resolved_Date__c >= :thirtyDaysAgo
            ];
            metrics.put('resolvedLast30Days', resolvedLast30Days);
            
            // Unauthorized access attempts
            Integer unauthorizedAttempts = [
                SELECT COUNT() 
                FROM Compliance_Violation__c 
                WHERE Violation_Type__c = 'Unauthorized Access Attempt'
            ];
            metrics.put('unauthorizedAttempts', unauthorizedAttempts);
            
            // Average resolution time
            List<AggregateResult> avgResults = [
                SELECT AVG(Resolution_Time_Days__c) avgDays
                FROM Compliance_Violation__c 
                WHERE Status__c = 'Resolved'
                AND Resolution_Time_Days__c != null
            ];
            Decimal avgResolutionTime = 0;
            if (!avgResults.isEmpty() && avgResults[0].get('avgDays') != null) {
                avgResolutionTime = (Decimal)avgResults[0].get('avgDays');
            }
            metrics.put('avgResolutionTime', avgResolutionTime.setScale(1));
            
            // Compliance score calculation
            Decimal openPercentage = totalViolations > 0 ? (Decimal)openViolations / totalViolations * 100 : 0;
            Decimal criticalPercentage = totalViolations > 0 ? (Decimal)criticalViolations / totalViolations * 100 : 0;
            Decimal complianceScore = 100 - openPercentage - (criticalPercentage * 2);
            if (complianceScore < 0) complianceScore = 0;
            metrics.put('complianceScore', complianceScore.setScale(0));
            
            // Severity breakdown
            Map<String, Integer> severityBreakdown = new Map<String, Integer>{
                'Critical' => 0,
                'High' => 0,
                'Medium' => 0,
                'Low' => 0
            };
            
            for (AggregateResult ar : [
                SELECT Severity__c, COUNT(Id) cnt 
                FROM Compliance_Violation__c 
                GROUP BY Severity__c
            ]) {
                String severity = (String)ar.get('Severity__c');
                Integer count = (Integer)ar.get('cnt');
                severityBreakdown.put(severity, count);
            }
            metrics.put('severityBreakdown', severityBreakdown);
            
            // Type breakdown (last 30 days)
            Map<String, Integer> typeBreakdown = new Map<String, Integer>();
            
            for (AggregateResult ar : [
                SELECT Violation_Type__c, COUNT(Id) cnt 
                FROM Compliance_Violation__c 
                WHERE Violation_Date__c = LAST_N_DAYS:30
                GROUP BY Violation_Type__c
            ]) {
                String type = (String)ar.get('Violation_Type__c');
                Integer count = (Integer)ar.get('cnt');
                typeBreakdown.put(type, count);
            }
            metrics.put('typeBreakdown', typeBreakdown);
            
            return metrics;
            
        } catch (Exception e) {
            throw new AuraHandledException('Error getting dashboard metrics: ' + e.getMessage());
        }
    }
    
    @AuraEnabled(cacheable=false)
    public static List<Compliance_Violation__c> getRecentViolations() {
        try {
            return [
                SELECT Id, Violation_Type__c, Patient__c, Patient__r.Name, 
                       User__c, User__r.Name, Severity__c, Status__c, 
                       Violation_Date__c, Description__c
                FROM Compliance_Violation__c
                ORDER BY Violation_Date__c DESC
                LIMIT 10
            ];
        } catch (Exception e) {
            throw new AuraHandledException('Error getting recent violations: ' + e.getMessage());
        }
    }
}